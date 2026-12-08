-- Checks for 20261225000000_been_before.sql. Runs after 9i-booking-phone-check.sql (event 9c0, sessions 9c1 / 9c2).
-- 2222.. has not booked event 9c0 yet.

do $$ begin
  if exists (select 1 from pg_proc where proname = 'start_booking' and pronargs <> 7) then raise exception 'FAIL an older start_booking is still there'; end if;
  if has_function_privilege('anon', 'public.start_booking(uuid, jsonb, jsonb, text, text, text, boolean)', 'execute') then raise exception 'FAIL signed-out visitors can book'; end if;
  raise notice 'PASS start_booking takes the "been before" answer, and only signed-in people can run it';
end $$;

set role authenticated;

select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

select public.start_booking('5e550000-0000-0000-0000-0000000009c2', '[{"tier_id":"7e000000-0000-0000-0000-0000000009c0","qty":1}]', '{}', null, 'v1', '9812345678', true);

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$
declare g jsonb;
begin
  select x into g from jsonb_array_elements(public.host_guest_list('eeeeeeee-0000-0000-0000-0000000009c0')->'guests') x
  where x->>'phone' = '+919812345678';
  if g is null or (g->>'been_before')::boolean is distinct from true then raise exception 'FAIL the host does not see "been before: yes"'; end if;
  if not exists (select 1 from jsonb_array_elements(public.host_guest_list('eeeeeeee-0000-0000-0000-0000000009c0')->'guests') x
                 where x->>'phone' = '+919876543210' and x->'been_before' = 'null'::jsonb) then
    raise exception 'FAIL a booking made without the answer does not show as blank';
  end if;
  raise notice 'PASS the host sees each guest''s "been before" answer, blank on older bookings';
end $$;

reset role;
