-- Checks the security rules and the no-overselling hold. Each block prints PASS or stops with FAIL.
-- Users: 1111.. = host (unverified), 2222.. = guest, 3333.. = second guest.

insert into auth.users (id, email, phone, phone_confirmed_at, raw_user_meta_data) values
  ('11111111-1111-1111-1111-111111111111', 'host@example.com', '919800000001', now(), '{"full_name":"Asha Host"}'),
  ('22222222-2222-2222-2222-222222222222', 'guest@example.com', '', null, '{"full_name":"Ravi Guest"}'),
  ('33333333-3333-3333-3333-333333333333', 'g2@example.com', '919800000003', now(), '{"full_name":"Meera Two"}');

-- a Google user who adds a phone later: it counts only once confirmed
do $$ begin
  insert into auth.users (id, email, phone, raw_user_meta_data) values ('44444444-4444-4444-4444-444444444444', 'g4@example.com', '919800000004', '{"name":"Kabir"}');
  if (select phone from public.profiles where id = '44444444-4444-4444-4444-444444444444') is not null then raise exception 'FAIL unconfirmed phone counted'; end if;
  update auth.users set phone_confirmed_at = now() where id = '44444444-4444-4444-4444-444444444444';
  if (select phone from public.profiles where id = '44444444-4444-4444-4444-444444444444') <> '+919800000004' then raise exception 'FAIL confirmed phone not saved'; end if;
  if (select full_name from public.profiles where id = '44444444-4444-4444-4444-444444444444') <> 'Kabir' then raise exception 'FAIL name not saved'; end if;
  raise notice 'PASS phone counts only after the SMS code';
end $$;

-- approved: guests only see events of approved hosts (20261217000000_hide_unverified_hosts.sql); the new-host limit check
-- below switches it back to pending for a moment
insert into public.hosts (id, profile_id, slug, public_name, city, status) values
  ('aaaaaaaa-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 'asha-studio', 'Asha Studio', 'Jabalpur', 'approved');

insert into public.events (id, code, slug, host_id, title, kind, category, city, area, status, privacy, max_per_booking) values
  ('eeeeeeee-0000-0000-0000-000000000001', 'pub1code', 'public-one', 'aaaaaaaa-0000-0000-0000-000000000001', 'Public One', 'workshop', 'Art & Craft', 'Jabalpur', 'Napier Town', 'published', 'public', 4),
  ('eeeeeeee-0000-0000-0000-000000000002', 'lnk2code', 'link-two', 'aaaaaaaa-0000-0000-0000-000000000001', 'Link Two', 'event', 'House Party', 'Jabalpur', 'Gorakhpur', 'published', 'link_only', 2),
  ('eeeeeeee-0000-0000-0000-000000000003', 'soon3cde', 'soon-three', 'aaaaaaaa-0000-0000-0000-000000000001', 'Soon Three', 'workshop', 'Wellness', 'Jabalpur', 'Gwarighat', 'coming_soon', 'public', 4);

insert into public.event_secrets (event_id, full_address, invite_code_hash) values
  ('eeeeeeee-0000-0000-0000-000000000002', '12 Rooftop Lane', encode(sha256(convert_to('ROOF24', 'UTF8')), 'hex'));

insert into public.sessions (id, event_id, starts_at, capacity) values
  ('5e550000-0000-0000-0000-000000000001', 'eeeeeeee-0000-0000-0000-000000000001', now() + interval '2 days', 3),
  ('5e550000-0000-0000-0000-000000000002', 'eeeeeeee-0000-0000-0000-000000000002', now() + interval '3 days', 10);

insert into public.tiers (event_id, name, price_paise) values
  ('eeeeeeee-0000-0000-0000-000000000001', 'Seat', 149900), ('eeeeeeee-0000-0000-0000-000000000002', 'Entry', 39900);

-- ---- as a visitor (anon) ----
set role anon;

do $$ begin
  if (select count(*) from public.event_cards) <> 2 then raise exception 'FAIL anon should list 2 public events (published + coming soon), got %', (select count(*) from public.event_cards); end if;
  if exists (select 1 from public.event_cards where slug = 'link-two') then raise exception 'FAIL link-only event listed'; end if;
  raise notice 'PASS anon lists only public events';
end $$;

do $$ begin
  if public.event_detail(p_code => 'lnk2code') is null then raise exception 'FAIL link-only event not found by code'; end if;
  if public.event_detail(p_slug => 'link-two') is not null then raise exception 'FAIL link-only event found by slug'; end if;
  if public.event_detail(p_slug => 'public-one') -> 'sessions' -> 0 ->> 'left' <> '3' then raise exception 'FAIL seats left wrong'; end if;
  if public.event_detail(p_code => 'lnk2code')::text like '%Rooftop Lane%' then raise exception 'FAIL address leaked'; end if;
  raise notice 'PASS event_detail by slug/code, no address leak';
end $$;

do $$ begin
  perform * from public.event_secrets;
  raise exception 'FAIL anon read event_secrets';
exception when insufficient_privilege then raise notice 'PASS anon cannot read event_secrets';
end $$;

do $$ begin
  perform * from public.profiles;
  raise exception 'FAIL anon read profiles';
exception when insufficient_privilege then raise notice 'PASS anon cannot read profiles';
end $$;

do $$ begin
  perform public.place_hold('5e550000-0000-0000-0000-000000000001', 1);
  raise exception 'FAIL anon placed a hold';
exception when insufficient_privilege then raise notice 'PASS anon cannot hold seats';
end $$;

reset role;

-- place_hold() is internal since 20261209 (only start_booking() calls it); open it up here so its rules can be checked directly
grant execute on function public.place_hold(uuid, int, text) to authenticated;

-- ---- as guest 2222 (signed in) ----
set role authenticated;

select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

do $$ begin
  if (select count(*) from public.profiles) <> 1 then raise exception 'FAIL guest sees other profiles'; end if;
  if (select count(*) from public.events) <> 2 then raise exception 'FAIL guest should see 2 public events, got %', (select count(*) from public.events); end if;
  raise notice 'PASS guest sees only own profile and public events';
end $$;

do $$ begin
  perform public.place_hold('5e550000-0000-0000-0000-000000000001', 5);
  raise exception 'FAIL more than max_per_booking allowed';
exception when raise_exception then
  if sqlerrm <> 'bad_quantity' then raise; end if;
  raise notice 'PASS max tickets per booking enforced';
end $$;

do $$ begin
  perform public.place_hold('5e550000-0000-0000-0000-000000000001', 2);
  if public.seats_left('5e550000-0000-0000-0000-000000000001') <> 1 then raise exception 'FAIL hold did not reduce seats'; end if;
  perform public.place_hold('5e550000-0000-0000-0000-000000000001', 2);   -- replaces own hold, still 1 left
  if public.seats_left('5e550000-0000-0000-0000-000000000001') <> 1 then raise exception 'FAIL replacing own hold changed seats'; end if;
  raise notice 'PASS hold takes seats; one hold per person';
end $$;

do $$ begin
  perform public.place_hold('5e550000-0000-0000-0000-000000000002', 1, 'WRONG');
  raise exception 'FAIL wrong invite code accepted';
exception when raise_exception then
  if sqlerrm <> 'invite_code_wrong' then raise; end if;
  raise notice 'PASS wrong invite code refused';
end $$;

do $$ begin
  if public.check_invite('5e550000-0000-0000-0000-000000000002', ' roof24 ') <> 'ok' then raise exception 'FAIL right code refused by check_invite'; end if;
  perform public.place_hold('5e550000-0000-0000-0000-000000000002', 1);
  raise notice 'PASS right invite code (any case) accepted';
end $$;

do $$ begin
  perform * from public.event_secrets;
  if found then raise exception 'FAIL guest without confirmed booking sees address'; end if;
  raise notice 'PASS address hidden before a confirmed booking';
end $$;

-- Hosts without SMS (20261216000000_hosts_without_sms.sql): anyone signed in can apply as a pending host and leave a
-- phone number that only the owner can read. Everything is undone at the end so later checks see no new host.
do $$ begin
  begin
    insert into public.hosts (profile_id, slug, public_name, city) values ('22222222-2222-2222-2222-222222222222', 'ravi-x', 'Ravi', 'Jabalpur');
    if (select status from public.hosts where slug = 'ravi-x') <> 'pending' then raise exception 'FAIL new host not pending'; end if;
    begin
      insert into public.host_contacts (host_id, phone) values ((select id from public.hosts where slug <> 'ravi-x' limit 1), '+919876543210');
      raise exception 'FAIL phone saved on another host';
    exception when insufficient_privilege then null; end;
    begin
      insert into public.host_contacts (host_id, phone) values (public.my_host_id(), '12345');
      raise exception 'FAIL bad phone saved';
    exception when check_violation then null; end;
    insert into public.host_contacts (host_id, phone) values (public.my_host_id(), '+919876543210');
    -- a host sees only their own phone (20261229000000_profile_edit.sql), and can change it but not remove it
    if exists (select 1 from public.host_contacts where host_id <> public.my_host_id()) then raise exception 'FAIL a host can read host phone numbers'; end if;
    if not exists (select 1 from public.host_contacts where host_id = public.my_host_id()) then raise exception 'FAIL a host cannot see their own phone'; end if;
    update public.host_contacts set phone = '+919876500000' where host_id = public.my_host_id();
    if (select phone from public.host_contacts where host_id = public.my_host_id()) <> '+919876500000' then raise exception 'FAIL a host cannot change their phone'; end if;
    begin
      delete from public.host_contacts where host_id = public.my_host_id();
      raise exception 'FAIL a host removed their phone';
    exception when insufficient_privilege then null; end;
    raise exception 'undo';
  exception when raise_exception then if sqlerrm <> 'undo' then raise; end if; end;
  raise notice 'PASS hosts apply without SMS; their phone is saved for the owner only';
end $$;

do $$ begin
  perform public.register_interest('eeeeeeee-0000-0000-0000-000000000003', false, 'Also tell me about similar events in my city', '2026-12-04');
  if (select count(*) from public.interest) <> 1 then raise exception 'FAIL interest not saved'; end if;
  raise notice 'PASS interest saved with consent fields';
end $$;

-- ---- as guest 3333: the last seat ----
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$ begin
  perform public.place_hold('5e550000-0000-0000-0000-000000000001', 2);
  raise exception 'FAIL oversold: 2 seats held when 1 was left';
exception when raise_exception then
  if sqlerrm <> 'sold_out' then raise; end if;
  raise notice 'PASS no overselling';
end $$;

do $$ begin
  if (select count(*) from public.interest) <> 0 then raise exception 'FAIL another guest sees interest'; end if;
  raise notice 'PASS interest is private';
end $$;

-- ---- as the host (unverified) ----
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$ begin
  if (select count(*) from public.events) <> 3 then raise exception 'FAIL host should see all 3 own events'; end if;
  if public.interest_count('eeeeeeee-0000-0000-0000-000000000003') <> 1 then raise exception 'FAIL host interest count'; end if;
  perform * from public.interest;
  if found then raise exception 'FAIL host can read who is interested'; end if;
  raise notice 'PASS host sees own events and only an interest count';
end $$;

do $$ begin
  update public.hosts set status = 'approved' where profile_id = auth.uid();
  raise exception 'FAIL host approved themselves';
exception when insufficient_privilege then raise notice 'PASS hosts cannot verify themselves';
end $$;

-- hosts change events only through save_event() (checked in 93); the rules below are checked on the tables directly
reset role;

do $$ begin
  update public.hosts set status = 'pending' where id = 'aaaaaaaa-0000-0000-0000-000000000001'; -- undone with the block
  update public.events set status = 'published' where id = 'eeeeeeee-0000-0000-0000-000000000003';
  raise exception 'FAIL new host published a 3rd upcoming event';
exception when raise_exception then
  if sqlerrm <> 'new_host_limit' then raise; end if;
  raise notice 'PASS new-host event limit';
end $$;

-- optional host questions: off by default, at most 5, no sensitive questions
do $$ begin
  if (select guest_questions from public.events where code = 'pub1code') <> '[]'::jsonb then raise exception 'FAIL questions should be off by default'; end if;
  update public.events set guest_questions = '[{"id":"q1","label":"Your Instagram ID","kind":"text","required":false},{"id":"q2","label":"Veg or non-veg?","kind":"choice","required":true,"choices":["Veg","Non-veg"]}]'
  where code = 'pub1code';
  if jsonb_array_length(public.event_detail(p_slug => 'public-one') -> 'guest_questions') <> 2 then raise exception 'FAIL questions not shown on the event'; end if;
  begin
    update public.events set guest_questions = '[{"id":"q1","label":"Your Aadhaar number","kind":"text","required":true}]' where code = 'pub1code';
    raise exception 'FAIL sensitive question accepted';
  exception when check_violation then null; end;
  -- 8 questions + 3 agree ticks is the most allowed; "Other" box only on choice questions
  update public.events set guest_questions = (select jsonb_agg(jsonb_build_object('id', 'q' || g, 'label', 'Question ' || g, 'kind', 'yes_no', 'required', false)) from generate_series(1, 7) g)
    || '[{"id":"c1","label":"What interests you?","kind":"choice","required":true,"choices":["Talking","Listening"],"other":true},{"id":"a1","label":"I will respect everyone''s privacy","kind":"agree","required":true},{"id":"a2","label":"I will be on time","kind":"agree","required":true},{"id":"a3","label":"No photos","kind":"agree","required":true}]'::jsonb
    where code = 'pub1code';
  if jsonb_array_length(public.event_detail(p_slug => 'public-one') -> 'guest_questions') <> 11 then raise exception 'FAIL 8 questions + 3 agree ticks not saved'; end if;
  begin
    update public.events set guest_questions = (select jsonb_agg(jsonb_build_object('id', 'q' || g, 'label', 'Question ' || g, 'kind', 'yes_no', 'required', false)) from generate_series(1, 9) g) where code = 'pub1code';
    raise exception 'FAIL 9 questions accepted';
  exception when check_violation then null; end;
  begin
    update public.events set guest_questions = (select jsonb_agg(jsonb_build_object('id', 'a' || g, 'label', 'Rule number ' || g, 'kind', 'agree', 'required', true)) from generate_series(1, 4) g) where code = 'pub1code';
    raise exception 'FAIL 4 agree ticks accepted';
  exception when check_violation then null; end;
  begin
    update public.events set guest_questions = '[{"id":"a1","label":"I agree to the rules","kind":"agree","required":false}]' where code = 'pub1code';
    raise exception 'FAIL optional agree tick accepted';
  exception when check_violation then null; end;
  begin
    update public.events set guest_questions = '[{"id":"q1","label":"Your age","kind":"number","required":true,"other":true}]' where code = 'pub1code';
    raise exception 'FAIL Other box on a non-choice question accepted';
  exception when check_violation then null; end;
  begin
    update public.events set guest_questions = '[{"id":"q1","label":"How will you pay?","kind":"choice","required":true,"choices":["Cash","UPI"]}]' where code = 'pub1code';
    raise exception 'FAIL sensitive choice accepted';
  exception when check_violation then null; end;
  raise notice 'PASS host questions are optional, limited and never sensitive';
end $$;

reset role;

revoke execute on function public.place_hold(uuid, int, text) from authenticated;

select 'ALL CHECKS DONE' as result;
