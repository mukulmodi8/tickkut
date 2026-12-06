-- Guest-list mode for link-only events: the host adds phone numbers or emails, and only those accounts can book.
-- A forwarded link or invite code is then no use to anyone else.
alter table public.events add column guest_list_only boolean not null default false;

-- "98765 43210", "+91 98765-43210" -> "+919876543210"; emails lower-cased. Null if it is neither.
create function public.guest_entry(p text) returns text
language sql immutable set search_path = public as $$
  select case
    when trim(p) ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$' then lower(trim(p))
    when length(regexp_replace(p, '\D', '', 'g')) = 10 then '+91' || regexp_replace(p, '\D', '', 'g')
    when length(regexp_replace(p, '\D', '', 'g')) = 12 and regexp_replace(p, '\D', '', 'g') like '91%' then '+' || regexp_replace(p, '\D', '', 'g')
  end;
$$;

-- The host turns the guest list on or off and replaces its entries (up to 500). Returns how many entries were saved.
create function public.set_guest_list(p_event uuid, p_on boolean, p_entries text[]) returns int
language plpgsql security definer set search_path = public as $$
declare
  v_event public.events%rowtype;
  v_clean text[];
  v_bad text;
begin
  if not public.owns_event(p_event) then raise exception 'not_found'; end if;
  select * into v_event from public.events where id = p_event;
  if v_event.status in ('ended', 'cancelled') then raise exception 'event_closed'; end if;
  if p_on and v_event.privacy <> 'link_only' then raise exception 'guest_list_link_only'; end if;
  select e into v_bad from unnest(coalesce(p_entries, '{}')) e where trim(e) <> '' and public.guest_entry(e) is null limit 1;
  if v_bad is not null then raise exception 'bad_guest_entry: %', left(v_bad, 60); end if;
  select coalesce(array_agg(distinct public.guest_entry(e)), '{}') into v_clean from unnest(coalesce(p_entries, '{}')) e where trim(e) <> '';
  if cardinality(v_clean) > 500 then raise exception 'too_many_guests'; end if;
  if p_on and cardinality(v_clean) = 0 then raise exception 'guest_list_empty'; end if;
  delete from public.event_invites where event_id = p_event;
  insert into public.event_invites (event_id, phone, email, invited_by)
  select p_event, case when x like '+%' then x end, case when x like '%@%' then x end, auth.uid() from unnest(v_clean) x;
  update public.events set guest_list_only = p_on where id = p_event;
  return cardinality(v_clean);
end;
$$;

-- What the host's guest-list box shows.
create function public.host_guest_invites(p_event uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select case when public.owns_event(p_event) then jsonb_build_object(
    'on', (select guest_list_only from public.events where id = p_event),
    'entries', coalesce((select jsonb_agg(coalesce(i.phone, i.email) order by i.created_at, coalesce(i.phone, i.email))
                         from public.event_invites i where i.event_id = p_event), '[]'::jsonb)) end;
$$;

-- What a link-only event's booking box needs to ask for: 'guest_list', 'code' or 'open'. Never the code or the list.
create function public.event_access(p_event uuid) returns text
language sql stable security definer set search_path = public as $$
  select case when e.privacy <> 'link_only' then 'open' when e.guest_list_only then 'guest_list'
              when s.invite_code_hash is not null then 'code' else 'open' end
  from public.events e left join public.event_secrets s on s.event_id = e.id
  where e.id = p_event and public.event_is_live(e.id);
$$;

create or replace function public.place_hold(p_session uuid, p_qty int, p_invite text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  v_event public.events%rowtype;
  v_hash text;
  v_try public.invite_attempts.id%type;
  v_id uuid;
begin
  if v_user is null then raise exception 'sign_in_required'; end if;
  perform 1 from public.sessions where id = p_session and cancelled_at is null and starts_at > now() for update;
  if not found then raise exception 'session_closed'; end if;
  select e.* into v_event from public.events e join public.sessions s on s.event_id = e.id where s.id = p_session;
  if v_event.status <> 'published' or not public.event_is_live(v_event.id) then raise exception 'not_on_sale'; end if;
  if p_qty < 1 or p_qty > v_event.max_per_booking then raise exception 'bad_quantity'; end if;
  if v_event.privacy = 'link_only' and v_event.guest_list_only then
    if not exists (select 1 from public.event_invites i join public.profiles p on p.id = v_user
                   where i.event_id = v_event.id
                     and ((i.phone is not null and i.phone = p.phone) or (i.email is not null and lower(i.email) = lower(p.email)))) then
      raise exception 'not_on_guest_list';
    end if;
  elsif v_event.privacy = 'link_only' then
    select invite_code_hash into v_hash from public.event_secrets where event_id = v_event.id;
    if v_hash is not null then
      select a.id into v_try from public.invite_attempts a
      where a.user_id = v_user and a.event_id = v_event.id and a.ok and a.used_at is null and a.tried_at > now() - interval '10 minutes'
      order by a.tried_at desc limit 1;
      if v_try is null then raise exception 'invite_code_wrong'; end if;
      update public.invite_attempts set used_at = now() where id = v_try;
    end if;
  elsif v_event.privacy = 'approval' then
    if not exists (select 1 from public.join_requests r where r.event_id = v_event.id and r.user_id = v_user
                   and r.status = 'approved' and (r.pay_by is null or r.pay_by > now()))
       and not exists (select 1 from public.event_invites i join public.profiles p on p.id = v_user
                   where i.event_id = v_event.id and (i.phone = p.phone or lower(i.email) = lower(p.email))) then
      raise exception 'approval_required';
    end if;
  end if;
  delete from public.holds where session_id = p_session and user_id = v_user;   -- one hold per person per session
  if public.seats_left(p_session) < p_qty then raise exception 'sold_out'; end if;
  insert into public.holds (session_id, user_id, qty, expires_at)
  values (p_session, v_user, p_qty, now() + make_interval(mins => public.setting_int('hold_minutes')))
  returning id into v_id;
  return v_id;
end;
$$;

revoke execute on function public.set_guest_list(uuid, boolean, text[]), public.host_guest_invites(uuid), public.event_access(uuid), public.guest_entry(text) from public, anon;

grant execute on function public.set_guest_list(uuid, boolean, text[]), public.host_guest_invites(uuid) to authenticated;

grant execute on function public.event_access(uuid) to anon, authenticated;
