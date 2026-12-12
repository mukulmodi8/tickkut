-- Checks for 20270111000000_booking_opens_directions.sql. Host 1111 (Asha Studio) makes a free event whose booking opens later.

reset role;

update public.hosts set status = 'approved' where id = 'aaaaaaaa-0000-0000-0000-000000000001';

delete from public.email_outbox;

set role authenticated;

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$
declare
  v uuid;
  base jsonb := jsonb_build_object('title', 'Opens Later 9u', 'kind', 'event', 'category', 'Meetups', 'area', 'Napier Town', 'duration_min', 60,
    'max_per_booking', 4, 'status', 'draft', 'full_address', '12 Old Lane', 'directions', '  Blue gate, opposite the temple ',
    'sessions', jsonb_build_array(jsonb_build_object('starts_at', now() + interval '5 days', 'capacity', 10)),
    'tiers', jsonb_build_array(jsonb_build_object('name', 'Entry', 'price_paise', 0)));
begin
  begin
    perform public.save_event_form(null, base || jsonb_build_object('booking_opens_at', now() + interval '6 days'));
    raise exception 'FAIL booking may open after the event';
  exception when raise_exception then if sqlerrm <> 'bad_booking_open' then raise; end if; end;
  if exists (select 1 from public.events where title = 'Opens Later 9u') then raise exception 'FAIL a refused save left an event behind'; end if;
  begin
    perform public.save_event_form(null, base || jsonb_build_object('booking_opens_at', now() + interval '2 days', 'ticket_mode', 'phases', 'tiers', jsonb_build_array(
      jsonb_build_object('name', 'A', 'price_paise', 0, 'quantity', 5, 'ends_at', now() + interval '1 day'),
      jsonb_build_object('name', 'B', 'price_paise', 0, 'quantity', 5))));
    raise exception 'FAIL a phase may end before booking opens';
  exception when raise_exception then if sqlerrm <> 'phase_before_open' then raise; end if; end;
  v := public.save_event_form(null, base || jsonb_build_object('booking_opens_at', now() + interval '2 days'));
  if (public.event_preview(v) ->> 'booking_opens_at')::timestamptz is distinct from now() + interval '2 days' then raise exception 'FAIL preview has no opening time'; end if;
  if (select directions from public.event_secrets where event_id = v) <> 'Blue gate, opposite the temple' then raise exception 'FAIL directions not saved'; end if;
  raise notice 'PASS the opening time and directions are saved; booking must open before the event and before a phase ends';
end $$;

reset role;

update public.events set status = 'published' where title = 'Opens Later 9u';

select set_config('t9u.session', (select s.id::text from public.sessions s join public.events e on e.id = s.event_id where e.title = 'Opens Later 9u'), false);

select set_config('t9u.items', (select jsonb_build_array(jsonb_build_object('tier_id', t.id, 'qty', 1))::text from public.tiers t join public.events e on e.id = t.event_id where e.title = 'Opens Later 9u'), false);

select set_config('t9u.code', (select code from public.events where title = 'Opens Later 9u'), false);

set role authenticated;

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$
declare d jsonb := public.event_detail(p_code => current_setting('t9u.code'));
begin
  if d ->> 'booking_opens_at' is null then raise exception 'FAIL guests do not see the opening time'; end if;
  if d::text like '%Blue gate%' or d::text like '%Old Lane%' then raise exception 'FAIL address or directions shown before booking'; end if;
  begin
    perform public.start_booking(current_setting('t9u.session')::uuid, current_setting('t9u.items')::jsonb, '{}', null, 'v1');
    raise exception 'FAIL booked before booking opens';
  exception when raise_exception then if sqlerrm <> 'not_open_yet' then raise; end if; end;
  raise notice 'PASS nobody can book before booking opens, and the address and directions stay hidden';
end $$;

reset role;

update public.events set booking_opens_at = now() - interval '1 minute' where title = 'Opens Later 9u';

set role authenticated;

do $$
declare v uuid; b jsonb;
begin
  v := public.start_booking(current_setting('t9u.session')::uuid, current_setting('t9u.items')::jsonb, '{}', null, 'v1');
  b := public.my_bookings(v) -> 0;
  if b -> 'event' ->> 'directions' is distinct from 'Blue gate, opposite the temple' then raise exception 'FAIL directions not on the ticket: %', b; end if;
  raise notice 'PASS booking works once it opens, and the ticket shows the directions';
end $$;

reset role;

do $$ begin
  if not exists (select 1 from public.email_outbox where subject = 'Your ticket: Opens Later 9u' and body_text like '%How to reach: Blue gate, opposite the temple%') then
    raise exception 'FAIL directions missing from the ticket email';
  end if;
  raise notice 'PASS the ticket email has the directions';
end $$;
