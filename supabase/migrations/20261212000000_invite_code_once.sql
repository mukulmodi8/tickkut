-- Invite codes: a right code now counts for one booking only, within 10 minutes.
-- Before, a right code opened booking for an hour, so booking again with an empty box went through.
alter table public.invite_attempts add column used_at timestamptz;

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
  if v_event.privacy = 'link_only' then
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
