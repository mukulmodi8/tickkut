-- Checks for 20270101000000_late_booking.sql. Runs after 9n-profile-edit-check.sql.
-- Event 9a1 of host 1111.. (Asha Studio): date A started 10 minutes ago, date B 40 minutes ago, date C is in 3 days.

reset role;

update public.hosts set status = 'approved' where id = 'aaaaaaaa-0000-0000-0000-000000000001';

insert into public.events (id, code, slug, host_id, title, kind, category, city, area, status, privacy, max_per_booking) values
  ('eeeeeeee-0000-0000-0000-0000000009a1', 'late9acd', 'late-door-9a', 'aaaaaaaa-0000-0000-0000-000000000001', 'Late Door Night', 'event', 'Meetups', 'Jabalpur', 'Civil Lines', 'draft', 'public', 4);

insert into public.sessions (id, event_id, starts_at, capacity) values
  ('5e550000-0000-0000-0000-0000000009a1', 'eeeeeeee-0000-0000-0000-0000000009a1', now() - interval '10 minutes', 5),
  ('5e550000-0000-0000-0000-0000000009a2', 'eeeeeeee-0000-0000-0000-0000000009a1', now() - interval '40 minutes', 5),
  ('5e550000-0000-0000-0000-0000000009a3', 'eeeeeeee-0000-0000-0000-0000000009a1', now() + interval '3 days', 5);

insert into public.tiers (id, event_id, name, price_paise) values
  ('7e000000-0000-0000-0000-0000000009a1', 'eeeeeeee-0000-0000-0000-0000000009a1', 'Free', 0);

update public.events set status = 'published' where id = 'eeeeeeee-0000-0000-0000-0000000009a1';

set role authenticated;

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$ begin
  if jsonb_array_length(public.event_detail(p_code => 'late9acd') -> 'sessions') <> 1 then raise exception 'FAIL started dates are listed with late booking off'; end if;
  begin
    perform public.start_booking('5e550000-0000-0000-0000-0000000009a1', '[{"tier_id":"7e000000-0000-0000-0000-0000000009a1","qty":1}]', '{}', null, 'v1');
    raise exception 'FAIL booked a started date with late booking off';
  exception when raise_exception then if sqlerrm <> 'session_closed' then raise; end if; end;
  raise notice 'PASS with late booking off, a date closes when it starts';
end $$;

select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

do $$ begin
  begin
    perform public.set_late_booking('eeeeeeee-0000-0000-0000-0000000009a1', 30);
    raise exception 'FAIL a stranger changed late booking';
  exception when raise_exception then if sqlerrm <> 'not_found' then raise; end if; end;
  raise notice 'PASS only the host sets late booking';
end $$;

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$ begin
  begin
    perform public.set_late_booking('eeeeeeee-0000-0000-0000-0000000009a1', 45);
    raise exception 'FAIL an odd late booking time was saved';
  exception when raise_exception then if sqlerrm <> 'bad_late_booking' then raise; end if; end;
  perform public.set_late_booking('eeeeeeee-0000-0000-0000-0000000009a1', 30);
  if (public.host_event('eeeeeeee-0000-0000-0000-0000000009a1') ->> 'late_booking_min')::int <> 30 then raise exception 'FAIL editor does not show 30'; end if;
  raise notice 'PASS host keeps booking open 30 minutes after the start';
end $$;

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$
declare
  d jsonb := public.event_detail(p_code => 'late9acd');
begin
  if jsonb_array_length(d -> 'sessions') <> 2 or d -> 'sessions' -> 0 ->> 'id' <> '5e550000-0000-0000-0000-0000000009a1' then
    raise exception 'FAIL the date that started 10 minutes ago is not listed first: %', d -> 'sessions';
  end if;
  if (d -> 'sessions' -> 0 ->> 'sales_end')::timestamptz > now() + interval '21 minutes' then raise exception 'FAIL sales_end is not start + 30 minutes'; end if;
  if not exists (select 1 from public.event_cards where slug = 'late-door-9a') then raise exception 'FAIL not in the event lists'; end if;
  perform public.start_booking('5e550000-0000-0000-0000-0000000009a1', '[{"tier_id":"7e000000-0000-0000-0000-0000000009a1","qty":1}]', '{}', null, 'v1');
  begin
    perform public.start_booking('5e550000-0000-0000-0000-0000000009a2', '[{"tier_id":"7e000000-0000-0000-0000-0000000009a1","qty":1}]', '{}', null, 'v1');
    raise exception 'FAIL booked a date that started 40 minutes ago';
  exception when raise_exception then if sqlerrm <> 'session_closed' then raise; end if; end;
  raise notice 'PASS guests book up to 30 minutes after the start, not later';
end $$;

reset role;
