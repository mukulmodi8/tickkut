-- Checks for 20270105000000_ticket_phases.sql. Runs after 9p-ratings-check.sql.
-- Event 9q1 of host 1111.. (Asha Studio) sells in phases: 2 early bird at Rs 299 (ends in 1 day), 2 at Rs 500 (ends in 2
-- days), then 2 at Rs 700. Guests 3333 and 4444 buy.

reset role;

update public.hosts set status = 'approved' where id = 'aaaaaaaa-0000-0000-0000-000000000001';

insert into public.events (id, code, slug, host_id, title, kind, category, city, area, status, privacy, max_per_booking, ticket_mode, phase_rollover) values
  ('eeeeeeee-0000-0000-0000-0000000009b1', 'phase9qx', 'phase-night-9q', 'aaaaaaaa-0000-0000-0000-000000000001', 'Phase Night', 'event', 'Meetups', 'Jabalpur', 'Civil Lines', 'draft', 'public', 4, 'phases', true);

insert into public.sessions (id, event_id, starts_at, capacity) values
  ('5e550000-0000-0000-0000-0000000009b1', 'eeeeeeee-0000-0000-0000-0000000009b1', now() + interval '5 days', 6);

insert into public.tiers (id, event_id, name, price_paise, sort, quantity, ends_at) values
  ('7e000000-0000-0000-0000-0000000009b1', 'eeeeeeee-0000-0000-0000-0000000009b1', 'Early bird', 29900, 0, 2, now() + interval '1 day'),
  ('7e000000-0000-0000-0000-0000000009b2', 'eeeeeeee-0000-0000-0000-0000000009b1', 'Early bird 2', 50000, 1, 2, now() + interval '2 days'),
  ('7e000000-0000-0000-0000-0000000009b3', 'eeeeeeee-0000-0000-0000-0000000009b1', 'Final', 70000, 2, 2, null);

update public.events set status = 'published' where id = 'eeeeeeee-0000-0000-0000-0000000009b1';

set role authenticated;

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$
declare
  ph jsonb := public.event_detail(p_code => 'phase9qx') -> 'sessions' -> 0 -> 'phases';
begin
  if ph -> 0 ->> 'state' <> 'on_sale' or (ph -> 0 ->> 'left')::int <> 2 or ph -> 1 ->> 'state' <> 'upcoming' or ph -> 2 ->> 'state' <> 'upcoming' then
    raise exception 'FAIL start: %', ph;
  end if;
  if public.event_detail(p_code => 'phase9qx') ->> 'ticket_mode' <> 'phases' then raise exception 'FAIL ticket_mode not shown'; end if;
  begin
    perform public.start_booking('5e550000-0000-0000-0000-0000000009b1', '[{"tier_id":"7e000000-0000-0000-0000-0000000009b2","qty":1}]', '{}', null, 'v1');
    raise exception 'FAIL booked phase 2 while early bird is on sale';
  exception when raise_exception then if sqlerrm <> 'phase_closed' then raise; end if; end;
  begin
    perform public.start_booking('5e550000-0000-0000-0000-0000000009b1', '[{"tier_id":"7e000000-0000-0000-0000-0000000009b1","qty":3}]', '{}', null, 'v1');
    raise exception 'FAIL booked 3 of 2 early bird tickets';
  exception when raise_exception then if sqlerrm <> 'phase_sold_out' then raise; end if; end;
  perform public.start_booking('5e550000-0000-0000-0000-0000000009b1', '[{"tier_id":"7e000000-0000-0000-0000-0000000009b1","qty":2}]', '{}', null, 'v1');
  raise notice 'PASS only the phase on sale can be booked, and no more than it has left';
end $$;

select set_config('request.jwt.claim.sub', '44444444-4444-4444-4444-444444444444', false);

do $$
declare
  ph jsonb := public.event_detail(p_code => 'phase9qx') -> 'sessions' -> 0 -> 'phases';
begin
  if ph -> 0 ->> 'state' <> 'sold_out' or ph -> 1 ->> 'state' <> 'on_sale' or (ph -> 1 ->> 'left')::int <> 2 then
    raise exception 'FAIL early bird sold out (unpaid checkout counts) should open phase 2: %', ph;
  end if;
  begin
    perform public.start_booking('5e550000-0000-0000-0000-0000000009b1', '[{"tier_id":"7e000000-0000-0000-0000-0000000009b1","qty":1}]', '{}', null, 'v1');
    raise exception 'FAIL booked a sold-out early bird';
  exception when raise_exception then if sqlerrm <> 'phase_closed' then raise; end if; end;
  perform public.start_booking('5e550000-0000-0000-0000-0000000009b1', '[{"tier_id":"7e000000-0000-0000-0000-0000000009b2","qty":1}]', '{}', null, 'v1');
  raise notice 'PASS when early bird sells out, phase 2 goes on sale at once';
end $$;

reset role;

-- phase 2 runs out of time with 1 of its 2 tickets left
update public.tiers set ends_at = now() - interval '1 minute' where id = '7e000000-0000-0000-0000-0000000009b2';

do $$
declare ph jsonb;
begin
  ph := public.phase_state('5e550000-0000-0000-0000-0000000009b1');
  if ph -> 1 ->> 'state' <> 'ended' or ph -> 2 ->> 'state' <> 'on_sale' or (ph -> 2 ->> 'left')::int <> 3 then
    raise exception 'FAIL with roll-over on, the 1 ticket left in phase 2 should move to the final phase (3 left): %', ph;
  end if;
  update public.events set phase_rollover = false where id = 'eeeeeeee-0000-0000-0000-0000000009b1';
  ph := public.phase_state('5e550000-0000-0000-0000-0000000009b1');
  if (ph -> 2 ->> 'left')::int <> 2 then raise exception 'FAIL with roll-over off, the final phase should keep its own 2: %', ph; end if;
  update public.events set phase_rollover = true where id = 'eeeeeeee-0000-0000-0000-0000000009b1';
  raise notice 'PASS a phase ends at its time; its unsold tickets move on only when the host chose so';
end $$;

do $$
declare ph jsonb;
begin
  -- the early-bird checkout runs out unpaid: its 2 tickets are on sale again at the early-bird price
  update public.holds set expires_at = now() - interval '1 minute'
  where id = (select hold_id from public.bookings where user_id = '33333333-3333-3333-3333-333333333333' and session_id = '5e550000-0000-0000-0000-0000000009b1' and status = 'pending');
  ph := public.phase_state('5e550000-0000-0000-0000-0000000009b1');
  if ph -> 0 ->> 'state' <> 'on_sale' or (ph -> 0 ->> 'left')::int <> 2 then raise exception 'FAIL released early-bird tickets not back on sale: %', ph; end if;
  if public.phase_state((select id from public.sessions where event_id <> 'eeeeeeee-0000-0000-0000-0000000009b1' limit 1)) is not null then
    raise exception 'FAIL an event with ticket types has phases';
  end if;
  raise notice 'PASS unpaid early-bird tickets go back on sale; events with ticket types are untouched';
end $$;

set role authenticated;

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$
declare
  base jsonb := jsonb_build_object('title', 'Phased Workshop', 'kind', 'event', 'category', 'Meetups', 'area', 'Napier Town',
    'duration_min', 120, 'max_per_booking', 4, 'status', 'draft', 'ticket_mode', 'phases', 'phase_rollover', false,
    'sessions', jsonb_build_array(jsonb_build_object('starts_at', now() + interval '10 days', 'capacity', 1)));
  v uuid;
begin
  v := public.save_event_phased(null, base || jsonb_build_object('tiers', jsonb_build_array(
    jsonb_build_object('name', 'Early bird', 'price_paise', 29900, 'quantity', 40, 'ends_at', now() + interval '3 days'),
    jsonb_build_object('name', 'Early bird 2', 'price_paise', 50000, 'quantity', 30, 'ends_at', now() + interval '6 days'),
    jsonb_build_object('name', 'Final', 'price_paise', 70000, 'quantity', 30, 'ends_at', now() + interval '9 days'))));
  if (select capacity from public.sessions where event_id = v) <> 100 then raise exception 'FAIL date capacity is not 40 + 30 + 30'; end if;
  if (select ticket_mode from public.events where id = v) <> 'phases' or (select phase_rollover from public.events where id = v) then raise exception 'FAIL mode or roll-over not saved'; end if;
  if (select ends_at from public.tiers where event_id = v and sort = 2) is not null then raise exception 'FAIL the final phase kept an end time'; end if;
  if (select quantity from public.tiers where event_id = v and sort = 1) <> 30 then raise exception 'FAIL phase quantity not saved'; end if;
  begin
    perform public.save_event_phased(v, base || jsonb_build_object('tiers', jsonb_build_array(
      jsonb_build_object('name', 'A', 'price_paise', 100, 'quantity', 5, 'ends_at', now() + interval '3 days'),
      jsonb_build_object('name', 'B', 'price_paise', 200, 'quantity', 5, 'ends_at', now() + interval '2 days'),
      jsonb_build_object('name', 'C', 'price_paise', 300, 'quantity', 5))));
    raise exception 'FAIL phase 2 ends before phase 1';
  exception when raise_exception then if sqlerrm <> 'bad_phase_time' then raise; end if; end;
  begin
    perform public.save_event_phased(v, base || jsonb_build_object('tiers', jsonb_build_array(jsonb_build_object('name', 'A', 'price_paise', 100, 'quantity', 5))));
    raise exception 'FAIL one phase accepted';
  exception when raise_exception then if sqlerrm <> 'phase_count' then raise; end if; end;
  begin
    perform public.save_event_phased(v, base || jsonb_build_object('tiers', jsonb_build_array(
      jsonb_build_object('name', 'A', 'price_paise', 100, 'quantity', 5), jsonb_build_object('name', 'B', 'price_paise', 200))));
    raise exception 'FAIL a phase without a quantity accepted';
  exception when raise_exception then if sqlerrm <> 'bad_phase_qty' then raise; end if; end;
  if (select quantity from public.tiers where event_id = v and sort = 0) <> 40 then raise exception 'FAIL a refused save changed the event'; end if;
  perform public.save_event_phased(v, (base - 'ticket_mode') || jsonb_build_object('tiers', jsonb_build_array(
    jsonb_build_object('name', 'Entry', 'price_paise', 0))));
  if (select ticket_mode from public.events where id = v) <> 'types' or exists (select 1 from public.tiers where event_id = v and quantity is not null) then
    raise exception 'FAIL switching back to ticket types did not clear the phases';
  end if;
  raise notice 'PASS the editor saves phases (capacity = their total) and refuses bad ones without changing anything';
end $$;

reset role;

set role authenticated;

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

-- 20270106000000_next_phase_and_preview.sql: the host starts the next phase by hand (phase_state is checked as the database owner)
do $$
declare
  base jsonb := jsonb_build_object('title', 'Manual Phases', 'kind', 'event', 'category', 'Meetups', 'area', 'Napier Town',
    'duration_min', 60, 'max_per_booking', 4, 'status', 'draft', 'ticket_mode', 'phases', 'phase_rollover', true,
    'sessions', jsonb_build_array(jsonb_build_object('starts_at', now() + interval '10 days', 'capacity', 1)));
  v uuid;
begin
  v := public.save_event_phased(null, base || jsonb_build_object('tiers', jsonb_build_array(
    jsonb_build_object('name', 'Early bird', 'price_paise', 29900, 'quantity', 4),
    jsonb_build_object('name', 'Early bird 2', 'price_paise', 50000, 'quantity', 3, 'ends_at', now() + interval '6 days'),
    jsonb_build_object('name', 'Final', 'price_paise', 70000, 'quantity', 3))));
  if public.next_phase(v) <> 'Early bird 2' then raise exception 'FAIL next_phase did not open phase 2'; end if;
end $$;

reset role;

do $$
declare ph jsonb := public.phase_state((select s.id from public.sessions s join public.events e on e.id = s.event_id where e.title = 'Manual Phases'));
begin
  if ph -> 0 ->> 'state' <> 'ended' or ph -> 1 ->> 'state' <> 'on_sale' or (ph -> 1 ->> 'left')::int <> 7 then
    raise exception 'FAIL after next_phase, early bird should be ended and its 4 moved to phase 2 (7 left): %', ph;
  end if;
end $$;

set role authenticated;

do $$
declare
  v uuid := (select id from public.events where title = 'Manual Phases');
  t jsonb;
begin
  if public.next_phase(v) <> 'Final' then raise exception 'FAIL second next_phase did not open the final phase'; end if;
  begin
    perform public.next_phase(v);
    raise exception 'FAIL next_phase went past the last phase';
  exception when raise_exception then if sqlerrm <> 'last_phase' then raise; end if; end;
  -- the editor sends the end times back as they are now: saving again must still pass
  select jsonb_agg(jsonb_build_object('id', id, 'name', name, 'price_paise', price_paise, 'quantity', quantity, 'ends_at', ends_at) order by sort)
    into t from public.tiers where event_id = v;
  perform public.save_event_phased(v, jsonb_build_object('title', 'Manual Phases', 'kind', 'event', 'category', 'Meetups', 'area', 'Napier Town',
    'duration_min', 60, 'max_per_booking', 4, 'status', 'draft', 'ticket_mode', 'phases', 'phase_rollover', true, 'tiers', t,
    'sessions', (select jsonb_agg(jsonb_build_object('id', id, 'starts_at', starts_at, 'capacity', capacity)) from public.sessions where event_id = v)));
  perform set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);
  begin
    perform public.next_phase(v);
    raise exception 'FAIL a guest moved the host''s phase';
  exception when raise_exception then if sqlerrm not in ('not_a_host', 'not_found') then raise; end if; end;
end $$;

reset role;

do $$
declare ph jsonb := public.phase_state((select s.id from public.sessions s join public.events e on e.id = s.event_id where e.title = 'Manual Phases'));
begin
  if ph -> 2 ->> 'state' <> 'on_sale' or (ph -> 2 ->> 'left')::int <> 10 then raise exception 'FAIL final phase should be on sale with 3 + 7 moved on: %', ph; end if;
  raise notice 'PASS the host can start the next phase by hand (unsold tickets move on), never past the last one, and save again; guests cannot';
end $$;

set role authenticated;

-- event_preview(): the host sees their draft as guests will; nobody else does
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$
declare v uuid := (select id from public.events where title = 'Manual Phases');
begin
  if public.event_preview(v) -> 'card' ->> 'status' <> 'draft' or jsonb_array_length(public.event_preview(v) -> 'tiers') <> 3
     or public.event_preview(v) -> 'host' is null or jsonb_array_length(public.event_preview(v) -> 'sessions') <> 1 then
    raise exception 'FAIL host preview of a draft: %', public.event_preview(v);
  end if;
  if public.event_detail(p_code => (select code from public.events where id = v)) is not null then raise exception 'FAIL a draft is public'; end if;
  perform set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);
  if public.event_preview(v) is not null then raise exception 'FAIL a guest previewed the host''s draft'; end if;
  raise notice 'PASS a host can preview a draft event as guests will see it; nobody else can';
end $$;

reset role;
