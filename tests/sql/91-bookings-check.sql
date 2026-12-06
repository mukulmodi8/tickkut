-- Phase 3 checks: start_booking, answers, fee, free bookings, cancel, expiry, privacy. Runs after 90-rules-check.sql.
reset role;

-- the test host is verified, so the new-host event limit does not get in the way here
update public.hosts set status = 'approved', verified_at = now() where id = 'aaaaaaaa-0000-0000-0000-000000000001';

insert into public.events (id, code, slug, host_id, title, kind, category, city, area, venue_name, venue_is_private, status, privacy, max_per_booking, guest_questions) values
  ('eeeeeeee-0000-0000-0000-000000000004', 'bk4code', 'book-four', 'aaaaaaaa-0000-0000-0000-000000000001', 'Book Four', 'event', 'Meetups', 'Jabalpur', 'Wright Town', 'A home in Wright Town', true, 'published', 'public', 4,
   '[{"id":"age","label":"Age group","kind":"choice","required":true,"choices":["18-25","26+"],"other":true},{"id":"ig","label":"Instagram ID","kind":"text","required":false},{"id":"ok","label":"I agree to the rules","kind":"agree","required":true}]');

insert into public.event_secrets (event_id, full_address) values ('eeeeeeee-0000-0000-0000-000000000004', '7 Secret Street');

insert into public.sessions (id, event_id, starts_at, capacity) values
  ('5e550000-0000-0000-0000-000000000004', 'eeeeeeee-0000-0000-0000-000000000004', now() + interval '4 days', 5);

insert into public.tiers (id, event_id, name, price_paise, sort) values
  ('7e000000-0000-0000-0000-000000000001', 'eeeeeeee-0000-0000-0000-000000000004', 'Free pass', 0, 0),
  ('7e000000-0000-0000-0000-000000000002', 'eeeeeeee-0000-0000-0000-000000000004', 'Paid seat', 19900, 1);

set role anon;

do $$ begin
  perform public.start_booking('5e550000-0000-0000-0000-000000000004', '[{"tier_id":"7e000000-0000-0000-0000-000000000002","qty":1}]', '{}', null, 'v1');
  raise exception 'FAIL anon started a booking';
exception when insufficient_privilege then raise notice 'PASS anon cannot book';
end $$;

reset role;

set role authenticated;

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$
declare ok jsonb := '{"age":"18-25","ok":true}';
begin
  begin
    perform public.start_booking('5e550000-0000-0000-0000-000000000004', '[{"tier_id":"7e000000-0000-0000-0000-000000000002","qty":1}]', '{"age":"18-25"}', null, 'v1');
    raise exception 'FAIL booked without ticking the rules';
  exception when raise_exception then if sqlerrm <> 'answer_required' then raise; end if; end;
  begin
    perform public.start_booking('5e550000-0000-0000-0000-000000000004', '[{"tier_id":"7e000000-0000-0000-0000-000000000002","qty":1}]', '{"ok":true}', null, 'v1');
    raise exception 'FAIL booked without a required answer';
  exception when raise_exception then if sqlerrm <> 'answer_required' then raise; end if; end;
  begin
    perform public.start_booking('5e550000-0000-0000-0000-000000000004', '[{"tier_id":"7e000000-0000-0000-0000-000000000002","qty":1}]', '{"age":"99+","ok":true}', null, 'v1');
    raise exception 'FAIL made-up choice accepted';
  exception when raise_exception then if sqlerrm <> 'answer_invalid' then raise; end if; end;
  begin
    perform public.start_booking('5e550000-0000-0000-0000-000000000004', '[{"tier_id":"7e000000-0000-0000-0000-000000000001","qty":0}]', ok, null, 'v1');
    raise exception 'FAIL zero tickets accepted';
  exception when raise_exception then if sqlerrm <> 'bad_quantity' then raise; end if; end;
  begin
    perform public.start_booking('5e550000-0000-0000-0000-000000000004', (select jsonb_build_array(jsonb_build_object('tier_id', id, 'qty', 1)) from public.tiers where name = 'Seat'), ok, null, 'v1');
    raise exception 'FAIL ticket type from another event accepted';
  exception when raise_exception then if sqlerrm <> 'bad_quantity' then raise; end if; end;
  begin
    perform public.start_booking('5e550000-0000-0000-0000-000000000004', '[{"tier_id":"7e000000-0000-0000-0000-000000000002","qty":1}]', ok, null, null);
    raise exception 'FAIL booking without the terms version';
  exception when raise_exception then if sqlerrm <> 'terms_required' then raise; end if; end;
  if public.seats_left('5e550000-0000-0000-0000-000000000004') <> 5 then raise exception 'FAIL a refused booking kept seats'; end if;
  raise notice 'PASS bookings need valid tickets, answers and the rules tick';
end $$;

do $$
declare b jsonb; id1 uuid; id2 uuid;
begin
  id1 := public.start_booking('5e550000-0000-0000-0000-000000000004', '[{"tier_id":"7e000000-0000-0000-0000-000000000002","qty":2}]',
    '{"age":"Other: Thirty","ok":true,"ig":"  @meera  ","sneaky":"extra"}', null, 'v1');
  b := public.my_bookings(id1) -> 0;
  if b ->> 'state' <> 'awaiting_payment' then raise exception 'FAIL paid booking state %', b ->> 'state'; end if;
  if (b ->> 'ticket_paise')::int <> 39800 or (b ->> 'fee_paise')::int <> 5060 or (b ->> 'total_paise')::int <> 44860 then raise exception 'FAIL price or fee wrong: %', b; end if;
  if b ->> 'entry_code' is not null then raise exception 'FAIL entry code before payment'; end if;
  if b -> 'answers' <> '{"age":"Other: Thirty","ig":"@meera","ok":true}'::jsonb then raise exception 'FAIL answers not cleaned: %', b -> 'answers'; end if;
  if b -> 'event' ->> 'address' is not null or b -> 'event' ->> 'venue' <> 'Wright Town' then raise exception 'FAIL address shown before confirmation'; end if;
  if public.seats_left('5e550000-0000-0000-0000-000000000004') <> 3 then raise exception 'FAIL paid booking did not hold seats'; end if;
  id2 := public.start_booking('5e550000-0000-0000-0000-000000000004', '[{"tier_id":"7e000000-0000-0000-0000-000000000002","qty":1}]', '{"age":"26+","ok":true}', null, 'v1');
  if public.my_bookings(id1) -> 0 ->> 'state' <> 'cancelled' then raise exception 'FAIL earlier unpaid checkout not replaced'; end if;
  if public.seats_left('5e550000-0000-0000-0000-000000000004') <> 4 then raise exception 'FAIL replaced checkout kept its seats'; end if;
  perform public.cancel_booking(id2);
  if public.seats_left('5e550000-0000-0000-0000-000000000004') <> 5 then raise exception 'FAIL cancelled checkout kept its seats'; end if;
  raise notice 'PASS paid checkout holds seats, adds the fee per paid ticket, and can be replaced or cancelled';
end $$;

do $$
declare b jsonb; id1 uuid;
begin
  id1 := public.start_booking('5e550000-0000-0000-0000-000000000004', '[{"tier_id":"7e000000-0000-0000-0000-000000000001","qty":2}]', '{"age":"18-25","ok":true}', null, 'v1');
  b := public.my_bookings(id1) -> 0;
  if b ->> 'state' <> 'confirmed' or (b ->> 'fee_paise')::int <> 0 or b ->> 'entry_code' is null then raise exception 'FAIL free booking not confirmed: %', b; end if;
  if b -> 'event' ->> 'address' <> '7 Secret Street' then raise exception 'FAIL confirmed guest does not see the address'; end if;
  if public.seats_left('5e550000-0000-0000-0000-000000000004') <> 3 then raise exception 'FAIL free booking seats wrong'; end if;
  if exists (select 1 from public.holds where session_id = '5e550000-0000-0000-0000-000000000004') then raise exception 'FAIL free booking left a hold'; end if;
  id1 := public.start_booking('5e550000-0000-0000-0000-000000000004', '[{"tier_id":"7e000000-0000-0000-0000-000000000001","qty":1},{"tier_id":"7e000000-0000-0000-0000-000000000002","qty":1}]', '{"age":"18-25","ok":true}', null, 'v1');
  if (public.my_bookings(id1) -> 0 ->> 'fee_paise')::int <> 2530 then raise exception 'FAIL fee charged on free tickets'; end if;
  begin
    perform public.cancel_booking((select (x ->> 'id')::uuid from jsonb_array_elements(public.my_bookings()) x where x ->> 'state' = 'confirmed' limit 1));
    raise exception 'FAIL a confirmed booking was cancelled from checkout';
  exception when raise_exception then if sqlerrm <> 'not_found' then raise; end if; end;
  raise notice 'PASS free bookings confirm at once with an entry code; no fee on free tickets';
end $$;

-- another guest sees none of it and cannot cancel it
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

do $$ begin
  if exists (select 1 from jsonb_array_elements(public.my_bookings()) x where x -> 'event' ->> 'title' = 'Book Four') then raise exception 'FAIL guest sees another guest''s bookings'; end if;
  if exists (select 1 from public.bookings where event_id = 'eeeeeeee-0000-0000-0000-000000000004') then raise exception 'FAIL guest reads another guest''s booking rows'; end if;
  begin
    perform public.cancel_booking((select id from public.bookings limit 1));
    perform public.cancel_booking('00000000-0000-0000-0000-000000000000');
    raise exception 'FAIL cancelled a booking that is not yours';
  exception when raise_exception then if sqlerrm <> 'not_found' then raise; end if; end;
  raise notice 'PASS bookings are private to the guest';
end $$;

-- the unpaid checkout runs out of time: shown as expired, then cancelled by the nightly clean-up, seats back
reset role;

do $$
declare v uuid;
begin
  select b.id into v from public.bookings b where b.event_id = 'eeeeeeee-0000-0000-0000-000000000004' and b.status = 'pending';
  if v is null then raise exception 'FAIL no unpaid checkout to expire'; end if;
  update public.holds set expires_at = now() - interval '1 minute' where id = (select hold_id from public.bookings where id = v);
  perform set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
  if public.my_bookings(v) -> 0 ->> 'state' <> 'expired' then raise exception 'FAIL ran-out checkout not shown as expired'; end if;
  if public.seats_left('5e550000-0000-0000-0000-000000000004') <> 3 then raise exception 'FAIL expired hold still takes seats'; end if;
  perform public.purge_personal_data();
  if (select status from public.bookings where id = v) <> 'cancelled' then raise exception 'FAIL expired checkout not cancelled by clean-up'; end if;
  raise notice 'PASS unpaid checkouts expire and release their seats';
end $$;
