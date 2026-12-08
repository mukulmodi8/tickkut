-- Booking form asks for a mobile number, so hosts get a phone for every guest even while SMS sign-in is off.
-- 1. profiles.contact_phone: the number the guest typed last time (not checked by SMS, never used for sign-in or invites).
-- 2. start_booking(..., p_phone): checks the number (Indian mobile, 10 digits), puts it on the booking and remembers it.
--    A verified phone (profiles.phone) still wins. The site asks for a number when the account has neither.

alter table public.profiles add column contact_phone text check (contact_phone ~ '^\+91[6-9][0-9]{9}$');

drop function public.start_booking(uuid, jsonb, jsonb, text, text);

create function public.start_booking(p_session uuid, p_items jsonb, p_answers jsonb default '{}'::jsonb,
  p_invite text default null, p_terms_version text default null, p_phone text default null) returns uuid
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
  insert into public.bookings (event_id, session_id, user_id, hold_id, guest_name, guest_phone, guest_email, answers,
    status, ticket_paise, fee_paise, terms_version, paid_at)
  values (v_event.id, p_session, v_user, case when v_ticket > 0 then v_hold end, v_profile.full_name, coalesce(v_profile.phone, v_phone, v_profile.contact_phone),
    v_profile.email, v_answers, case when v_ticket > 0 then 'pending' else 'confirmed' end::public.booking_status,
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

revoke execute on function public.start_booking(uuid, jsonb, jsonb, text, text, text) from public, anon;

grant execute on function public.start_booking(uuid, jsonb, jsonb, text, text, text) to authenticated;
