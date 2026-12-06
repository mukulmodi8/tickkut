-- Booking fixes from the 2026-12-06 audit (SECURITY-AUDIT-2026-12-06.md, ponytail audit 1, 4, 5, 6).
-- 1. Guests can cancel a free ticket before the date starts (the event page already promised this): cancel_free_booking().
-- 2. Hosts no longer read the bookings table directly. They see guests only through host_guest_list(), which keeps
--    to confirmed guests and host_list_days (14) after the date. Before this, a host could read every booking's name,
--    phone, email and answers, cancelled and unpaid ones too, until the 90-day clean-up.
-- 3. start_booking() locks the date before it checks the per-person limit, so two taps at the same moment wait for each
--    other instead of both passing the check.
-- 4. place_hold() can no longer be called on its own (only start_booking() uses it), and one person can have at most
--    3 unpaid checkouts on other dates at once, so a few accounts cannot keep events looking sold out.
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

drop policy bookings_read on public.bookings;

create policy bookings_read on public.bookings for select to authenticated using (user_id = auth.uid() or public.is_owner());

revoke execute on function public.place_hold(uuid, int, text) from public, anon, authenticated;

create or replace function public.start_booking(p_session uuid, p_items jsonb, p_answers jsonb default '{}'::jsonb,
  p_invite text default null, p_terms_version text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  v_event public.events%rowtype;
  v_profile public.profiles%rowtype;
  v_qty int;
  v_paid_qty int;
  v_ticket int;
  v_hold uuid;
  v_id uuid;
  v_answers jsonb;
begin
  if v_user is null then raise exception 'sign_in_required'; end if;
  if coalesce(length(trim(p_terms_version)), 0) = 0 then raise exception 'terms_required'; end if;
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
  select sum((i ->> 'qty')::int), sum((i ->> 'qty')::int) filter (where t.price_paise > 0), sum((i ->> 'qty')::int * t.price_paise)
    into v_qty, v_paid_qty, v_ticket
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
  insert into public.bookings (event_id, session_id, user_id, hold_id, guest_name, guest_phone, guest_email, answers,
    status, ticket_paise, fee_paise, terms_version, paid_at)
  values (v_event.id, p_session, v_user, case when v_ticket > 0 then v_hold end, v_profile.full_name, v_profile.phone,
    v_profile.email, v_answers, case when v_ticket > 0 then 'pending' else 'confirmed' end::public.booking_status,
    v_ticket, coalesce(v_paid_qty, 0) * public.setting_int('booking_fee_paise'), trim(p_terms_version), null)
  returning id into v_id;
  insert into public.booking_items (booking_id, tier_id, qty, unit_paise)
  select v_id, t.id, (i ->> 'qty')::int, t.price_paise
  from jsonb_array_elements(p_items) i join public.tiers t on t.id::text = i ->> 'tier_id';
  -- free: the seats are now taken by the confirmed booking, so the hold is no longer needed
  if v_ticket = 0 then delete from public.holds where id = v_hold; end if;
  return v_id;
end;
$$;

-- The guest gives back a free ticket before the date starts; the spots go back on sale at once.
-- Paid tickets are final (see the cancellation policy). Not after anyone on the ticket has been checked in.
create function public.cancel_free_booking(p_booking uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.bookings b set status = 'cancelled', cancelled_at = now()
  from public.sessions s
  where b.id = p_booking and b.user_id = auth.uid() and b.status = 'confirmed' and b.ticket_paise = 0
    and b.checked_in_count = 0 and s.id = b.session_id and s.starts_at > now();
  if not found then raise exception 'not_cancellable'; end if;
end;
$$;

revoke execute on function public.cancel_free_booking(uuid) from public, anon;

grant execute on function public.cancel_free_booking(uuid) to authenticated;
