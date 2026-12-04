-- Phase 3 (2026-12-05): bookings, seat holds and tickets.
-- start_booking(): holds the seats (place_hold, so no overselling), checks the guest's answers against the event's
--   optional questions, works out ticket price + convenience fee, and makes the booking.
--   Free bookings are confirmed at once. Paid ones wait as "pending" for payment (Razorpay, phase 4) until the hold runs out.
-- cancel_booking(): the guest leaves checkout; the held seats go back on sale at once.
-- my_bookings(): the signed-in guest's bookings with event, date, tickets and entry code (full address only when confirmed).
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

-- The guest's replies, checked against the event's questions. Returns only known answers, cleaned.
-- Shape: {"<question id>": "text" | true}. "Other" answers are stored as "Other: <what they typed>".
create function public.clean_answers(p_questions jsonb, p_answers jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare
  q jsonb;
  v jsonb;
  t text;
  v_out jsonb := '{}'::jsonb;
begin
  if p_answers is null or jsonb_typeof(p_answers) <> 'object' then p_answers := '{}'::jsonb; end if;
  for q in select * from jsonb_array_elements(coalesce(p_questions, '[]'::jsonb)) loop
    v := p_answers -> (q ->> 'id');
    if q ->> 'kind' = 'agree' then
      if v is distinct from 'true'::jsonb then raise exception 'answer_required'; end if;
      v_out := v_out || jsonb_build_object(q ->> 'id', true);
      continue;
    end if;
    t := case when jsonb_typeof(v) = 'string' then trim(v #>> '{}') when jsonb_typeof(v) = 'number' then v::text else '' end;
    if t = '' then
      if (q ->> 'required')::boolean then raise exception 'answer_required'; end if;
      continue;
    end if;
    if q ->> 'kind' = 'yes_no' and t not in ('Yes', 'No') then raise exception 'answer_invalid'; end if;
    if q ->> 'kind' = 'number' and (t !~ '^[0-9]{1,4}$') then raise exception 'answer_invalid'; end if;
    if q ->> 'kind' = 'text' and length(t) > 80 then raise exception 'answer_invalid'; end if;
    if q ->> 'kind' = 'choice' and not (
         exists (select 1 from jsonb_array_elements_text(q -> 'choices') c where c = t)
         or (coalesce((q ->> 'other')::boolean, false) and t ~ '^Other: .{1,60}$')) then
      raise exception 'answer_invalid';
    end if;
    v_out := v_out || jsonb_build_object(q ->> 'id', t);
  end loop;
  return v_out;
end;
$$;

-- Starts a booking. p_items: [{"tier_id": "...", "qty": 2}, ...]. Returns the booking id.
create function public.start_booking(p_session uuid, p_items jsonb, p_answers jsonb default '{}'::jsonb,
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

-- The guest leaves checkout: the unpaid booking is cancelled and its seats go back on sale.
create function public.cancel_booking(p_booking uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_hold uuid;
begin
  update public.bookings set status = 'cancelled', cancelled_at = now()
  where id = p_booking and user_id = auth.uid() and status = 'pending'
  returning hold_id into v_hold;
  if not found then raise exception 'not_found'; end if;
  delete from public.holds where id = v_hold;
end;
$$;

-- The signed-in guest's bookings, newest date first. p_booking: just that one (for the checkout page).
-- state: confirmed | awaiting_payment (seats still held) | expired (hold ran out) | cancelled | refunded.
create function public.my_bookings(p_booking uuid default null) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by x ->> 'starts_at' desc), '[]'::jsonb) from (
    select jsonb_build_object(
      'id', b.id, 'entry_code', case when b.status = 'confirmed' then b.entry_code end,
      'state', case when b.status = 'pending' and h.expires_at > now() then 'awaiting_payment'
                    when b.status = 'pending' then 'expired' else b.status::text end,
      'hold_expires_at', case when b.status = 'pending' then h.expires_at end,
      'ticket_paise', b.ticket_paise, 'fee_paise', b.fee_paise, 'total_paise', b.total_paise,
      'answers', b.answers, 'created_at', b.created_at,
      'event', jsonb_build_object('id', e.id, 'title', e.title, 'slug', e.slug, 'code', e.code, 'privacy', e.privacy,
        'kind', e.kind, 'colors', to_jsonb(e.colors), 'area', e.area, 'city', e.city, 'host_name', hs.public_name,
        'venue', case when e.venue_is_private and b.status <> 'confirmed' then e.area else e.venue_name end,
        'address', case when b.status = 'confirmed' then sec.full_address end,
        'questions', e.guest_questions),
      'starts_at', s.starts_at, 'duration_min', e.duration_min, 'session_cancelled', s.cancelled_at is not null,
      'items', (select jsonb_agg(jsonb_build_object('name', t.name, 'qty', bi.qty, 'unit_paise', bi.unit_paise) order by t.sort)
                from public.booking_items bi join public.tiers t on t.id = bi.tier_id where bi.booking_id = b.id)
    ) as x
    from public.bookings b
    join public.events e on e.id = b.event_id
    join public.hosts hs on hs.id = e.host_id
    join public.sessions s on s.id = b.session_id
    left join public.holds h on h.id = b.hold_id
    left join public.event_secrets sec on sec.event_id = e.id
    where b.user_id = auth.uid() and (p_booking is null or b.id = p_booking)
  ) q;
$$;

-- Daily clean-up gains one job: unpaid bookings whose hold ran out are marked cancelled.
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
end;
$$;

revoke execute on function public.clean_answers(jsonb, jsonb), public.start_booking(uuid, jsonb, jsonb, text, text),
  public.cancel_booking(uuid), public.my_bookings(uuid) from public, anon;

grant execute on function public.start_booking(uuid, jsonb, jsonb, text, text), public.cancel_booking(uuid),
  public.my_bookings(uuid) to authenticated;
