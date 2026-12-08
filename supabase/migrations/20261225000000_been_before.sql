-- Every booking form asks "Have you ever attended <host>'s event before?" (Yes / No), before the mobile number.
-- 1. bookings.been_before: the guest's answer (null on bookings made before this question, or sent without it).
-- 2. start_booking(..., p_been_before): saves it. 3. host_guest_list: shows it to the host.

alter table public.bookings add column been_before boolean;

drop function public.start_booking(uuid, jsonb, jsonb, text, text, text);

create function public.start_booking(p_session uuid, p_items jsonb, p_answers jsonb default '{}'::jsonb,
  p_invite text default null, p_terms_version text default null, p_phone text default null,
  p_been_before boolean default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  v_event public.events%rowtype;
  v_profile public.profiles%rowtype;
  v_qty int;
  v_fee int;
  v_ticket int;
  v_hold uuid;
  v_id uuid;
  v_answers jsonb;
  v_phone text;
begin
  if v_user is null then raise exception 'sign_in_required'; end if;
  if coalesce(length(trim(p_terms_version)), 0) = 0 then raise exception 'terms_required'; end if;
  -- a mobile number typed on the booking form (10 digits, may start with +91, 91 or 0); kept as +91XXXXXXXXXX
  v_phone := regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g');
  if v_phone ~ '^(91|0)[6-9][0-9]{9}$' then v_phone := right(v_phone, 10); end if;
  if v_phone = '' then v_phone := null;
  elsif v_phone ~ '^[6-9][0-9]{9}$' then v_phone := '+91' || v_phone;
  else raise exception 'phone_invalid';
  end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'bad_quantity'; end if;
  -- lock the date first: bookings for the same date now run one after another, so the checks below see each other
  perform 1 from public.sessions where id = p_session for update;
  select e.* into v_event from public.events e join public.sessions s on s.event_id = e.id where s.id = p_session;
  if not found then raise exception 'session_closed'; end if;
  -- every line must be a ticket type of this event, with a positive whole number
  if exists (select 1 from jsonb_array_elements(p_items) i
             where jsonb_typeof(i -> 'qty') <> 'number' or (i ->> 'qty') !~ '^[0-9]+$' or (i ->> 'qty')::int < 1
                or not exists (select 1 from public.tiers t where t.event_id = v_event.id and t.id::text = i ->> 'tier_id'))
     or (select count(distinct i ->> 'tier_id') from jsonb_array_elements(p_items) i) <> jsonb_array_length(p_items) then
    raise exception 'bad_quantity';
  end if;
  select sum((i ->> 'qty')::int), sum((i ->> 'qty')::int * public.ticket_fee_paise(t.price_paise)), sum((i ->> 'qty')::int * t.price_paise)
    into v_qty, v_fee, v_ticket
  from jsonb_array_elements(p_items) i join public.tiers t on t.id::text = i ->> 'tier_id';
  -- the limit is per person per date: tickets this guest already has for the date count too
  if v_qty + coalesce((select sum(bi.qty) from public.bookings b join public.booking_items bi on bi.booking_id = b.id
                       where b.user_id = v_user and b.session_id = p_session and b.status = 'confirmed'), 0) > v_event.max_per_booking then
    raise exception 'over_limit';
  end if;
  -- at most 3 unpaid checkouts holding seats on other dates at once
  if v_ticket > 0 and (select count(*) from public.bookings b join public.holds h on h.id = b.hold_id
                       where b.user_id = v_user and b.status = 'pending' and b.session_id <> p_session and h.expires_at > now()) >= 3 then
    raise exception 'too_many_checkouts';
  end if;
  v_answers := public.clean_answers(v_event.guest_questions, p_answers);
  -- an earlier unpaid checkout for the same date is replaced (place_hold also drops its hold)
  update public.bookings set status = 'cancelled', cancelled_at = now()
  where user_id = v_user and session_id = p_session and status = 'pending';
  v_hold := public.place_hold(p_session, v_qty, p_invite);
  select * into v_profile from public.profiles where id = v_user;
  -- remembered for the next booking; never used as a sign-in or invite number (that is profiles.phone, checked by SMS)
  if v_phone is not null and v_profile.phone is null and v_phone is distinct from v_profile.contact_phone then
    update public.profiles set contact_phone = v_phone where id = v_user;
  end if;
  insert into public.bookings (event_id, session_id, user_id, hold_id, guest_name, guest_phone, guest_email, answers, been_before,
    status, ticket_paise, fee_paise, terms_version, paid_at)
  values (v_event.id, p_session, v_user, case when v_ticket > 0 then v_hold end, v_profile.full_name, coalesce(v_profile.phone, v_phone, v_profile.contact_phone),
    v_profile.email, v_answers, p_been_before, case when v_ticket > 0 then 'pending' else 'confirmed' end::public.booking_status,
    v_ticket, coalesce(v_fee, 0), trim(p_terms_version), null)
  returning id into v_id;
  insert into public.booking_items (booking_id, tier_id, qty, unit_paise)
  select v_id, t.id, (i ->> 'qty')::int, t.price_paise
  from jsonb_array_elements(p_items) i join public.tiers t on t.id::text = i ->> 'tier_id';
  -- free: the seats are now taken by the confirmed booking, so the hold is no longer needed
  if v_ticket = 0 then delete from public.holds where id = v_hold; end if;
  return v_id;
end;
$$;

revoke execute on function public.start_booking(uuid, jsonb, jsonb, text, text, text, boolean) from public, anon;

grant execute on function public.start_booking(uuid, jsonb, jsonb, text, text, text, boolean) to authenticated;

-- Same as 20261206000000_host_tools.sql, plus been_before.
create or replace function public.host_guest_list(p_event uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'questions', e.guest_questions,
    'guests', coalesce((select jsonb_agg(jsonb_build_object(
        'id', b.id, 'session_id', s.id, 'starts_at', s.starts_at, 'entry_code', b.entry_code,
        'name', coalesce(nullif(b.guest_name, ''), 'Guest'), 'phone', b.guest_phone, 'email', b.guest_email,
        'qty', (select sum(bi.qty) from public.booking_items bi where bi.booking_id = b.id),
        'items', (select string_agg(bi.qty || ' × ' || t.name, ', ' order by t.sort) from public.booking_items bi join public.tiers t on t.id = bi.tier_id where bi.booking_id = b.id),
        'answers', b.answers, 'been_before', b.been_before, 'checked_in', b.checked_in_count, 'checked_in_at', b.checked_in_at, 'booked_at', b.created_at)
        order by s.starts_at, b.guest_name)
      from public.bookings b join public.sessions s on s.id = b.session_id
      where b.event_id = e.id and b.status = 'confirmed' and s.cancelled_at is null
        and s.starts_at > now() - make_interval(days => public.setting_int('host_list_days'))), '[]'::jsonb))
  from public.events e
  where e.id = p_event and e.host_id = public.my_host_id();
$$;
