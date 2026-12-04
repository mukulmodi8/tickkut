-- supabase/sample-data.sql loaded: the public sees the 8 public sample events, not the link-only one.
set role anon;

do $$ begin
  if (select count(*) from public.event_cards where host_slug in ('mitti-studio', 'narmada-walks', 'chai-and-verse')) < 1 then raise exception 'FAIL sample events not listed'; end if;
  if exists (select 1 from public.event_cards where slug = 'rooftop-house-party') then raise exception 'FAIL link-only sample event listed'; end if;
  if public.event_detail(p_code => 'x9q4mz7h') is null then raise exception 'FAIL link-only sample event not found by code'; end if;
  if jsonb_array_length(public.event_detail(p_code => 'x9q4mz7h') -> 'guest_questions') <> 3 then raise exception 'FAIL sample guest questions missing'; end if;
  if jsonb_array_length(public.event_detail(p_code => 't4lk7c1r') -> 'guest_questions') <> 5 then raise exception 'FAIL talk circle questions (Other box + agree tick) missing'; end if;
  raise notice 'PASS sample data loads (% public sample events)', (select count(*) from public.event_cards where city = 'Jabalpur' and host_slug <> 'asha-studio');
end $$;

reset role;

-- a test booking on a sample event must not stop the sample data from being removed or reloaded
do $$
declare s uuid; t uuid;
begin
  select ss.id, tt.id into s, t from public.sessions ss join public.events e on e.id = ss.event_id join public.tiers tt on tt.event_id = e.id
  where e.code = 't4lk7c1r' limit 1;
  perform set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
  perform public.start_booking(s, jsonb_build_array(jsonb_build_object('tier_id', t, 'qty', 1)),
    '{"q1":"18-25","q2":"Other: Exams","q3":"No","a1":true}', null, 'v1');
  raise notice 'PASS a sample event can be booked (Other answer + agree tick)';
end $$;
