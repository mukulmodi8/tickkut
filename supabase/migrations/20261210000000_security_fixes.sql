-- Security fixes from the 2026-12-06 audit (SECURITY-AUDIT-2026-12-06.md: F6, F8, F10, F11, F13).
-- F6  Invite codes can no longer be guessed: check_invite() counts wrong tries (10 per hour per person per event) and
--     records a right answer; place_hold() then needs that right answer from the last hour. The tries are kept in a
--     separate call because a failed booking undoes everything it wrote, so it could never count its own wrong tries.
--     The site asks hosts for 6 to 20 characters; the 10-tries limit is what actually stops guessing.
-- F8  Hosts can no longer rename themselves (an approved host could take any name and keep the verified tick).
-- F10 Visitors no longer see hosts.profile_id (the host's account id).
-- F11 enquiries gets explicit grants (Supabase gives new tables broad default grants; row security blocked them, now both do).
-- F13 "I'm interested" saves the consent words kept here by version, not words sent by the browser.
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

-- ---------- F6: invite code tries ----------

create table public.invite_attempts (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  event_id uuid not null references public.events (id) on delete cascade,
  ok boolean not null,
  tried_at timestamptz not null default now()
);

create index invite_attempts_lookup on public.invite_attempts (user_id, event_id, tried_at desc);

alter table public.invite_attempts enable row level security;

revoke all on public.invite_attempts from anon, authenticated;

-- Checks the invite code for a date of a link-only event. Never raises for a wrong code, so the try is always counted.
-- Returns: ok | wrong | too_many_tries | not_needed (no code on this event).
create function public.check_invite(p_session uuid, p_code text) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  v_event uuid;
  v_hash text;
  v_ok boolean;
begin
  if v_user is null then raise exception 'sign_in_required'; end if;
  select e.id, sec.invite_code_hash into v_event, v_hash
  from public.sessions s join public.events e on e.id = s.event_id left join public.event_secrets sec on sec.event_id = e.id
  where s.id = p_session and e.privacy = 'link_only';
  if v_event is null or v_hash is null then return 'not_needed'; end if;
  if (select count(*) from public.invite_attempts a where a.user_id = v_user and a.event_id = v_event and not a.ok
        and a.tried_at > now() - interval '1 hour') >= 10 then
    return 'too_many_tries';
  end if;
  v_ok := encode(sha256(convert_to(upper(trim(coalesce(p_code, ''))), 'UTF8')), 'hex') = v_hash;
  insert into public.invite_attempts (user_id, event_id, ok) values (v_user, v_event, v_ok);
  return case when v_ok then 'ok' else 'wrong' end;
end;
$$;

-- place_hold() as before, except a link-only event with a code now needs a right check_invite() from the last hour.
-- p_invite is no longer read (kept so start_booking() keeps its shape).
create or replace function public.place_hold(p_session uuid, p_qty int, p_invite text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  v_event public.events%rowtype;
  v_hash text;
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
    if v_hash is not null and not exists (select 1 from public.invite_attempts a where a.user_id = v_user and a.event_id = v_event.id
                                          and a.ok and a.tried_at > now() - interval '1 hour') then
      raise exception 'invite_code_wrong';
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

-- Clean-up as before, plus invite tries older than a day.
create or replace function public.purge_personal_data() returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from public.interest i using public.events e
  where e.id = i.event_id and not i.consent_similar and e.announced_at is not null
    and e.announced_at < now() - make_interval(days => public.setting_int('interest_keep_days'));
  update public.bookings b set guest_name = null, guest_phone = null, guest_email = null, answers = '{}'::jsonb
  from public.sessions s
  where s.id = b.session_id and (b.guest_name is not null or b.answers <> '{}'::jsonb)
    and s.starts_at < now() - make_interval(days => public.setting_int('personal_data_days'));
  update public.join_requests j set answers = '{}'::jsonb
  where j.answers <> '{}'::jsonb
    and coalesce((select max(s.starts_at) from public.sessions s where s.event_id = j.event_id), j.created_at)
        < now() - make_interval(days => public.setting_int('personal_data_days'));
  update public.bookings b set status = 'cancelled', cancelled_at = now()
  where b.status = 'pending' and not exists (select 1 from public.holds h where h.id = b.hold_id and h.expires_at > now());
  delete from public.holds where expires_at < now() - interval '1 hour';
  delete from public.enquiries where created_at < now() - make_interval(days => public.setting_int('enquiry_keep_days'));
  delete from public.invite_attempts where tried_at < now() - interval '1 day';
end;
$$;

revoke execute on function public.check_invite(uuid, text) from public, anon;

grant execute on function public.check_invite(uuid, text) to authenticated;

-- ---------- F8: no self-renaming hosts ----------

revoke update (public_name) on public.hosts from authenticated;

-- ---------- F10: hide the host's account id from visitors ----------

revoke select on public.hosts from anon;

grant select (id, slug, public_name, about, city, status, verified_at, avatar_colors, created_at) on public.hosts to anon;

-- ---------- F11: explicit grants on enquiries ----------

revoke all on public.enquiries from anon, authenticated;

grant select on public.enquiries to authenticated;

-- ---------- F13: consent words kept by version ----------

create table public.consent_texts (
  version text primary key,
  text text not null
);

insert into public.consent_texts (version, text) values ('2026-12-04', 'Also tell me about similar events in my city');

alter table public.consent_texts enable row level security;

revoke all on public.consent_texts from anon, authenticated;

-- p_consent_text is no longer read: the words come from consent_texts for the version the page showed.
create or replace function public.register_interest(p_event uuid, p_consent_similar boolean, p_consent_text text, p_consent_version text)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_p public.profiles%rowtype;
  v_city text;
  v_words text;
  v_id uuid;
begin
  select * into v_p from public.profiles where id = auth.uid();
  if not found then raise exception 'sign_in_required'; end if;
  select city into v_city from public.events where id = p_event and status = 'coming_soon';
  if not found then raise exception 'not_coming_soon'; end if;
  select text into v_words from public.consent_texts where version = p_consent_version;
  if not found then raise exception 'bad_consent_version'; end if;
  if not coalesce(p_consent_similar, false) then v_words := ''; end if;
  -- tapped again (also after "Stop messages"): switch the same record back on with the consent given now
  update public.interest set opted_out_at = null, consent_similar = coalesce(p_consent_similar, false),
    consent_text = v_words, consent_version = p_consent_version, tapped_at = now()
  where id = (select i.id from public.interest i where i.event_id = p_event and i.user_id = v_p.id order by i.tapped_at desc limit 1)
  returning id into v_id;
  if found then return v_id; end if;
  insert into public.interest (event_id, user_id, name, phone, email, city, consent_similar, consent_text, consent_version)
  values (p_event, v_p.id, v_p.full_name, v_p.phone, v_p.email, v_city, coalesce(p_consent_similar, false), v_words, p_consent_version)
  on conflict do nothing
  returning id into v_id;
  return v_id;
end;
$$;
