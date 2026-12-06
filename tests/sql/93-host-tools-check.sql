-- Phase 5 checks: the host editor (save_event), dashboard, guest list, door check-in and calling off a date.
-- Runs after 92-enquiries-check.sql. Host 1111.. is Asha Studio (verified in 91); 5555.. becomes a second host.
reset role;

insert into auth.users (id, email, phone, phone_confirmed_at, raw_user_meta_data) values
  ('55555555-5555-5555-5555-555555555555', 'other@example.com', '919800000005', now(), '{"full_name":"Other Host"}');

insert into public.hosts (id, profile_id, slug, public_name, city, status) values
  ('aaaaaaaa-0000-0000-0000-000000000005', '55555555-5555-5555-5555-555555555555', 'other-host', 'Other Host', 'Jabalpur', 'approved');

set role authenticated;

-- a guest who is not a host cannot make events
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

do $$ begin
  perform public.save_event(null, '{"title":"Sneaky","kind":"event","category":"Meetups","area":"Sadar","duration_min":60,"max_per_booking":2}');
  raise exception 'FAIL a non-host made an event';
exception when raise_exception then
  if sqlerrm <> 'not_a_host' then raise; end if;
  raise notice 'PASS only hosts can make events';
end $$;

-- the host makes a draft with a date and two ticket types, then publishes it
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$
declare v uuid; v2 uuid; d jsonb;
begin
  v := public.save_event(null, jsonb_build_object('title', 'Clay Night', 'kind', 'workshop', 'category', 'Art & Craft', 'area', 'Napier Town',
    'venue_name', 'Mitti Studio', 'duration_min', 120, 'max_per_booking', 4, 'status', 'draft', 'learn', jsonb_build_array('Centre clay', ' ', 'Glaze'),
    'sessions', jsonb_build_array(jsonb_build_object('starts_at', now() + interval '3 days', 'capacity', 6)),
    'tiers', jsonb_build_array(jsonb_build_object('name', 'Free try', 'price_paise', 0), jsonb_build_object('name', 'Full seat', 'price_paise', 99900))));
  d := public.host_event(v);
  if d ->> 'status' <> 'draft' or d ->> 'slug' <> 'clay-night' or d ->> 'city' <> 'Jabalpur' then raise exception 'FAIL draft not saved right: %', d; end if;
  if jsonb_array_length(d -> 'sessions') <> 1 or jsonb_array_length(d -> 'tiers') <> 2 or jsonb_array_length(d -> 'learn') <> 2 then raise exception 'FAIL dates/tickets/points not saved'; end if;
  perform public.save_event(v, (d - 'status') || '{"status":"published"}');
  if (select status from public.events where id = v) <> 'published' then raise exception 'FAIL not published'; end if;
  if not exists (select 1 from jsonb_array_elements(public.host_events()) x where x ->> 'id' = v::text and (x ->> 'capacity')::int = 6) then raise exception 'FAIL dashboard missing the event'; end if;
  -- same title again: a different web address
  v2 := public.save_event(null, '{"title":"Clay Night","kind":"workshop","category":"Art & Craft","area":"Sadar","duration_min":60,"max_per_booking":2}');
  if (select slug from public.events where id = v2) = 'clay-night' then raise exception 'FAIL duplicate slug'; end if;
  raise notice 'PASS host creates, edits and publishes an event';
end $$;

do $$
declare base jsonb := '{"title":"Rule Test","kind":"event","category":"Meetups","area":"Sadar","duration_min":60,"max_per_booking":2}';
begin
  begin perform public.save_event(null, base || '{"status":"published"}'); raise exception 'FAIL published without a date';
  exception when raise_exception then if sqlerrm <> 'needs_date' then raise; end if; end;
  begin perform public.save_event(null, base || jsonb_build_object('sessions', jsonb_build_array(jsonb_build_object('starts_at', now() - interval '1 day', 'capacity', 5))));
    raise exception 'FAIL date in the past accepted';
  exception when raise_exception then if sqlerrm <> 'date_in_past' then raise; end if; end;
  begin perform public.save_event(null, base || '{"privacy":"approval"}'); raise exception 'FAIL approval event made';
  exception when raise_exception then if sqlerrm <> 'approval_later' then raise; end if; end;
  begin perform public.save_event(null, base || '{"status":"coming_soon"}'); raise exception 'FAIL coming soon without a note';
  exception when raise_exception then if sqlerrm <> 'needs_announce' then raise; end if; end;
  begin perform public.save_event(null, base || '{"guest_questions":[{"id":"a","label":"Your Aadhaar number","kind":"text","required":true}]}');
    raise exception 'FAIL sensitive question accepted';
  exception when raise_exception then if sqlerrm <> 'bad_questions' then raise; end if; end;
  begin perform public.save_event(null, base || '{"category":"Art & Craft"}'); raise exception 'FAIL workshop category on an event';
  exception when raise_exception then if sqlerrm <> 'bad_category' then raise; end if; end;
  raise notice 'PASS the editor rules hold (date, past dates, approval later, coming-soon note, questions, category)';
end $$;

-- link-only invite code: set, kept when not sent, removed with ""
do $$
declare v uuid; d jsonb;
begin
  v := public.save_event(null, '{"title":"Roof Party","kind":"event","category":"House Party","area":"Gorakhpur","duration_min":180,"max_per_booking":2,"privacy":"link_only","invite_code":"roof 99","venue_is_private":true,"full_address":"9 Roof Road","map_link":"javascript:alert(1)"}');
  if (select invite_code_hash from public.event_secrets where event_id = v) <> encode(sha256(convert_to('ROOF99', 'UTF8')), 'hex') then raise exception 'FAIL invite code not saved'; end if;
  if (select map_link from public.event_secrets where event_id = v) <> '' then raise exception 'FAIL unsafe map link kept'; end if;
  d := public.host_event(v);
  perform public.save_event(v, d - 'invite_code');
  if (select invite_code_hash from public.event_secrets where event_id = v) is null then raise exception 'FAIL invite code lost on save'; end if;
  perform public.save_event(v, d || '{"invite_code":""}');
  if (select invite_code_hash from public.event_secrets where event_id = v) is not null then raise exception 'FAIL invite code not removed'; end if;
  raise notice 'PASS invite codes are set, kept and removed';
end $$;

-- another host cannot read or change it
select set_config('request.jwt.claim.sub', '55555555-5555-5555-5555-555555555555', false);

do $$
declare v uuid := (select id from public.events where slug = 'clay-night');
begin
  if public.host_event(v) is not null or public.host_guest_list(v) is not null then raise exception 'FAIL other host reads the event'; end if;
  if exists (select 1 from jsonb_array_elements(public.host_events()) x where x ->> 'id' = v::text) then raise exception 'FAIL other host sees it on the dashboard'; end if;
  begin perform public.save_event(v, '{"title":"Hijack","kind":"workshop","category":"Art & Craft","area":"Sadar","duration_min":60,"max_per_booking":2}');
    raise exception 'FAIL other host edited the event';
  exception when raise_exception then if sqlerrm <> 'not_found' then raise; end if; end;
  begin perform public.check_in(v, 'ABCDEF'); raise exception 'FAIL other host checked someone in';
  exception when raise_exception then if sqlerrm <> 'not_found' then raise; end if; end;
  raise notice 'PASS hosts only see and change their own events';
end $$;

-- a guest books a free ticket
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

select public.start_booking((select s.id from public.sessions s join public.events e on e.id = s.event_id where e.slug = 'clay-night'),
  jsonb_build_array(jsonb_build_object('tier_id', (select t.id from public.tiers t join public.events e on e.id = t.event_id where e.slug = 'clay-night' and t.price_paise = 0), 'qty', 2)),
  '{}', null, 'v1');

-- now the host cannot remove what was booked, shrink below it, or unpublish
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$
declare v uuid := (select id from public.events where slug = 'clay-night'); d jsonb;
begin
  d := public.host_event(v);
  if (d -> 'sessions' -> 0 ->> 'sold')::int <> 2 then raise exception 'FAIL sold count wrong'; end if;
  begin perform public.save_event(v, d || '{"sessions":[]}'); raise exception 'FAIL booked date deleted';
  exception when raise_exception then if sqlerrm <> 'date_has_bookings' then raise; end if; end;
  begin perform public.save_event(v, jsonb_set(d, '{sessions,0,capacity}', '1')); raise exception 'FAIL capacity below sold';
  exception when raise_exception then if sqlerrm <> 'capacity_below_sold' then raise; end if; end;
  begin perform public.save_event(v, jsonb_set(d, '{tiers}', jsonb_build_array(d -> 'tiers' -> 1))); raise exception 'FAIL booked ticket type deleted';
  exception when raise_exception then if sqlerrm <> 'ticket_has_bookings' then raise; end if; end;
  begin perform public.save_event(v, d || '{"status":"draft"}'); raise exception 'FAIL unpublished with bookings';
  exception when raise_exception then if sqlerrm <> 'has_bookings' then raise; end if; end;
  perform public.save_event(v, jsonb_set(d, '{sessions,0,capacity}', '10'));
  if (select capacity from public.sessions where event_id = v) <> 10 then raise exception 'FAIL capacity not raised'; end if;
  raise notice 'PASS booked dates and tickets are protected';
end $$;

-- guest list and door check-in
do $$
declare v uuid := (select id from public.events where slug = 'clay-night'); g jsonb; code text; r jsonb;
begin
  g := public.host_guest_list(v) -> 'guests';
  if jsonb_array_length(g) <> 1 or g -> 0 ->> 'name' <> 'Ravi Guest' or (g -> 0 ->> 'qty')::int <> 2 then raise exception 'FAIL guest list wrong: %', g; end if;
  code := g -> 0 ->> 'entry_code';
  if public.check_in(v, code) ->> 'result' <> 'wrong_day' then raise exception 'FAIL checked in 3 days early'; end if;
  perform set_config('request.jwt.claim.sub', '', true);
end $$;

reset role;

update public.sessions set starts_at = now() + interval '1 hour' where event_id = (select id from public.events where slug = 'clay-night');

set role authenticated;

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$
declare v uuid := (select id from public.events where slug = 'clay-night'); code text; r jsonb;
begin
  code := public.host_guest_list(v) -> 'guests' -> 0 ->> 'entry_code';
  r := public.check_in(v, ' ' || lower(code) || ' ', 1);
  if r ->> 'result' <> 'ok' or (r ->> 'checked_in')::int <> 1 then raise exception 'FAIL first person not let in: %', r; end if;
  r := public.check_in(v, code);
  if r ->> 'result' <> 'ok' or (r ->> 'checked_in')::int <> 2 then raise exception 'FAIL second person not let in: %', r; end if;
  if public.check_in(v, code) ->> 'result' <> 'already' then raise exception 'FAIL ticket used twice'; end if;
  if public.check_in(v, 'ZZZZZZ') ->> 'result' <> 'not_found' then raise exception 'FAIL made-up code accepted'; end if;
  if (select (x ->> 'checked_in')::int from jsonb_array_elements(public.host_events()) x where x ->> 'id' = v::text) <> 2 then raise exception 'FAIL dashboard check-in count'; end if;
  perform public.undo_check_in((public.host_guest_list(v) -> 'guests' -> 0 ->> 'id')::uuid);
  if (public.host_guest_list(v) -> 'guests' -> 0 ->> 'checked_in')::int <> 0 then raise exception 'FAIL undo did not work'; end if;
  raise notice 'PASS door check-in lets each ticket in once';
end $$;

-- calling off a date: free tickets are cancelled; dates with paid tickets wait for refunds (phase 4)
do $$
declare v uuid := (select id from public.events where slug = 'clay-night'); s uuid;
begin
  s := (select id from public.sessions where event_id = v);
  perform set_config('request.jwt.claim.sub', '55555555-5555-5555-5555-555555555555', true);
  begin perform public.cancel_date(s); raise exception 'FAIL other host cancelled the date';
  exception when raise_exception then if sqlerrm <> 'not_found' then raise; end if; end;
  perform set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
  perform public.cancel_date(s);
  if (select cancelled_at from public.sessions where id = s) is null then raise exception 'FAIL date not called off'; end if;
  raise notice 'PASS a date with only free tickets can be called off';
end $$;

reset role;

-- (as postgres: hosts can no longer read the bookings table directly)
do $$ begin
  if exists (select 1 from public.bookings b join public.sessions s on s.id = b.session_id join public.events e on e.id = s.event_id
             where e.slug = 'clay-night' and s.cancelled_at is not null and b.status = 'confirmed') then
    raise exception 'FAIL free tickets still confirmed after the date was called off';
  end if;
end $$;

do $$
declare v uuid := (select id from public.events where slug = 'clay-night'); s uuid; b uuid;
begin
  insert into public.sessions (event_id, starts_at, capacity) values (v, now() + interval '5 days', 5) returning id into s;
  insert into public.bookings (event_id, session_id, user_id, status, ticket_paise, terms_version)
  values (v, s, '22222222-2222-2222-2222-222222222222', 'confirmed', 99900, 'v1') returning id into b;
  perform set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
  begin perform public.cancel_date(s); raise exception 'FAIL date with paid tickets called off before refunds exist';
  exception when raise_exception then if sqlerrm <> 'paid_tickets' then raise; end if; end;
  delete from public.bookings where id = b;
  raise notice 'PASS dates with paid tickets wait for refunds';
end $$;

select set_config('request.jwt.claim.sub', '', false);
