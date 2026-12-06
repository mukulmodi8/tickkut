-- Checks for the booking fixes (20261209000000_booking_fixes.sql). Runs after 97-payments-check.sql.
-- The "two taps at the same moment" check needs two connections, so it lives in run-checks.mjs.
reset role;

insert into auth.users (id, email) values
  ('98989898-9898-9898-9898-989898989801', 'fix98a@example.com'),
  ('98989898-9898-9898-9898-989898989802', 'fix98b@example.com');

insert into public.events (id, code, slug, host_id, title, kind, category, city, area, status, privacy, max_per_booking) values
  ('eeeeeeee-0000-0000-0000-000000009801', 'fix98code', 'fix-test-98', 'aaaaaaaa-0000-0000-0000-000000000001', 'Fix Test', 'event', 'Meetups', 'Jabalpur', 'Civil Lines', 'published', 'public', 4);

insert into public.sessions (id, event_id, starts_at, capacity) values
  ('5e550000-0000-0000-0000-000000009801', 'eeeeeeee-0000-0000-0000-000000009801', now() + interval '2 days', 10),
  ('5e550000-0000-0000-0000-000000009802', 'eeeeeeee-0000-0000-0000-000000009801', now() + interval '3 days', 10),
  ('5e550000-0000-0000-0000-000000009803', 'eeeeeeee-0000-0000-0000-000000009801', now() + interval '4 days', 10),
  ('5e550000-0000-0000-0000-000000009804', 'eeeeeeee-0000-0000-0000-000000009801', now() + interval '5 days', 10);

insert into public.tiers (id, event_id, name, price_paise, sort) values
  ('7e000000-0000-0000-0000-000000009801', 'eeeeeeee-0000-0000-0000-000000009801', 'Free', 0, 0),
  ('7e000000-0000-0000-0000-000000009802', 'eeeeeeee-0000-0000-0000-000000009801', 'Paid', 50000, 1);

set role authenticated;

-- ---- place_hold() cannot be called on its own any more ----
select set_config('request.jwt.claim.sub', '98989898-9898-9898-9898-989898989801', false);

do $$ begin
  perform public.place_hold('5e550000-0000-0000-0000-000000009801', 2);
  raise exception 'FAIL a guest placed a hold without booking';
exception when insufficient_privilege then raise notice 'PASS seats can only be held through a booking';
end $$;

-- ---- a guest gives back a free ticket ----
do $$
declare b uuid;
begin
  b := public.start_booking('5e550000-0000-0000-0000-000000009801', '[{"tier_id":"7e000000-0000-0000-0000-000000009801","qty":3}]', '{}', null, 'v1');
  if public.seats_left('5e550000-0000-0000-0000-000000009801') <> 7 then raise exception 'FAIL free booking did not take seats'; end if;
  -- someone else cannot cancel it
  perform set_config('request.jwt.claim.sub', '98989898-9898-9898-9898-989898989802', false);
  begin perform public.cancel_free_booking(b); raise exception 'FAIL another guest cancelled the booking';
  exception when raise_exception then if sqlerrm <> 'not_cancellable' then raise; end if; end;
  perform set_config('request.jwt.claim.sub', '98989898-9898-9898-9898-989898989801', false);
  perform public.cancel_free_booking(b);
  if public.seats_left('5e550000-0000-0000-0000-000000009801') <> 10 then raise exception 'FAIL spots not freed after cancelling'; end if;
  begin perform public.cancel_free_booking(b); raise exception 'FAIL cancelled twice';
  exception when raise_exception then if sqlerrm <> 'not_cancellable' then raise; end if; end;
  -- the guest can book again afterwards (the old ticket no longer counts toward the limit)
  perform public.start_booking('5e550000-0000-0000-0000-000000009801', '[{"tier_id":"7e000000-0000-0000-0000-000000009801","qty":4}]', '{}', null, 'v1');
  raise notice 'PASS guests can give back a free ticket, only their own, once';
end $$;

-- paid tickets, and tickets already used at the door, cannot be cancelled this way
reset role;

do $$
declare b uuid;
begin
  insert into public.bookings (event_id, session_id, user_id, status, ticket_paise, terms_version)
  values ('eeeeeeee-0000-0000-0000-000000009801', '5e550000-0000-0000-0000-000000009802', '98989898-9898-9898-9898-989898989801', 'confirmed', 50000, 'v1')
  returning id into b;
  perform set_config('t.paid98', b::text, false);
  update public.bookings set checked_in_count = 1
  where user_id = '98989898-9898-9898-9898-989898989801' and session_id = '5e550000-0000-0000-0000-000000009801' and status = 'confirmed';
end $$;

set role authenticated;

do $$ begin
  begin perform public.cancel_free_booking(current_setting('t.paid98')::uuid); raise exception 'FAIL a paid ticket was cancelled';
  exception when raise_exception then if sqlerrm <> 'not_cancellable' then raise; end if; end;
  begin
    perform public.cancel_free_booking((select id from public.bookings where session_id = '5e550000-0000-0000-0000-000000009801' and status = 'confirmed' and user_id = auth.uid()));
    raise exception 'FAIL a checked-in ticket was cancelled';
  exception when raise_exception then if sqlerrm <> 'not_cancellable' then raise; end if; end;
  raise notice 'PASS paid and checked-in tickets cannot be given back';
end $$;

-- ---- at most 3 unpaid checkouts on other dates ----
select set_config('request.jwt.claim.sub', '98989898-9898-9898-9898-989898989802', false);

do $$ begin
  perform public.start_booking('5e550000-0000-0000-0000-000000009801', '[{"tier_id":"7e000000-0000-0000-0000-000000009802","qty":1}]', '{}', null, 'v1');
  perform public.start_booking('5e550000-0000-0000-0000-000000009802', '[{"tier_id":"7e000000-0000-0000-0000-000000009802","qty":1}]', '{}', null, 'v1');
  perform public.start_booking('5e550000-0000-0000-0000-000000009803', '[{"tier_id":"7e000000-0000-0000-0000-000000009802","qty":1}]', '{}', null, 'v1');
  begin
    perform public.start_booking('5e550000-0000-0000-0000-000000009804', '[{"tier_id":"7e000000-0000-0000-0000-000000009802","qty":1}]', '{}', null, 'v1');
    raise exception 'FAIL a 4th unpaid checkout was allowed';
  exception when raise_exception then if sqlerrm <> 'too_many_checkouts' then raise; end if; end;
  -- trying again on a date already in checkout replaces it, and free tickets are never blocked
  perform public.start_booking('5e550000-0000-0000-0000-000000009803', '[{"tier_id":"7e000000-0000-0000-0000-000000009802","qty":2}]', '{}', null, 'v1');
  perform public.start_booking('5e550000-0000-0000-0000-000000009804', '[{"tier_id":"7e000000-0000-0000-0000-000000009801","qty":1}]', '{}', null, 'v1');
  raise notice 'PASS one person can have at most 3 unpaid checkouts at once';
end $$;

-- ---- hosts read guests only through host_guest_list() ----
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$ begin
  if exists (select 1 from public.bookings where event_id = 'eeeeeeee-0000-0000-0000-000000009801') then
    raise exception 'FAIL host reads the bookings table directly';
  end if;
  if exists (select 1 from public.booking_items bi join public.tiers t on t.id = bi.tier_id where t.event_id = 'eeeeeeee-0000-0000-0000-000000009801') then
    raise exception 'FAIL host reads booking items directly';
  end if;
  if jsonb_array_length(public.host_guest_list('eeeeeeee-0000-0000-0000-000000009801') -> 'guests') < 2 then
    raise exception 'FAIL host guest list lost its guests';
  end if;
  raise notice 'PASS hosts see guests only through the guest list';
end $$;

reset role;

select set_config('request.jwt.claim.sub', '', false);
