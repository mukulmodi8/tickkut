-- Checks for 20270110000000_kind_lock_host_drafts.sql. Runs after 9s-delete-draft-check.sql.
-- 1111 = host Asha, 3333 = guest (starts the host form), 2222 = made owner here and back again.

reset role;

insert into public.events (id, code, slug, host_id, title, kind, category, city, area, venue_name, status, privacy) values
  ('eeeeeeee-0000-0000-0000-00000000a7a1', 'kind9tl1', 'kind-live-9t', 'aaaaaaaa-0000-0000-0000-000000000001', 'Live clay class', 'workshop', 'Art & Craft', 'Jabalpur', 'Napier Town', 'Mitti', 'published', 'public'),
  ('eeeeeeee-0000-0000-0000-00000000a7a2', 'kind9td2', 'kind-draft-9t', 'aaaaaaaa-0000-0000-0000-000000000001', 'Draft clay class', 'workshop', 'Art & Craft', 'Jabalpur', 'Napier Town', 'Mitti', 'draft', 'public');

-- hosts save through save_event(); the trigger guards every path, so it is checked here as the signed-in host
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$ begin
  begin
    update public.events set kind = 'event', category = 'Meetups' where id = 'eeeeeeee-0000-0000-0000-00000000a7a1';
    raise exception 'FAIL host changed a live event from workshop to local event';
  exception when raise_exception then
    if sqlerrm <> 'kind_locked' then raise; end if;
  end;
  update public.events set kind = 'event', category = 'Meetups' where id = 'eeeeeeee-0000-0000-0000-00000000a7a2';
  if (select kind from public.events where id = 'eeeeeeee-0000-0000-0000-00000000a7a2') <> 'event' then raise exception 'FAIL draft kind not changed'; end if;
  update public.events set title = 'Live clay class!' where id = 'eeeeeeee-0000-0000-0000-00000000a7a1';
  raise notice 'PASS a live event''s type is locked for the host; drafts and other edits still work';
end $$;

set role authenticated;

do $$ begin
  begin
    perform public.admin_change_event_type('eeeeeeee-0000-0000-0000-00000000a7a1', 'Meetups');
    raise exception 'FAIL a host used admin_change_event_type';
  exception when raise_exception then
    if sqlerrm <> 'not_owner' then raise; end if;
  end;
  raise notice 'PASS only an owner can change the type of a live event';
end $$;

-- guest 3333 starts the host form and leaves
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

select public.save_host_draft('{"name":"Meera Art","phone":"+91 98765 43210","city":"Jabalpur","about":"Kids art"}');

select public.save_host_draft('{"name":"Meera Art Studio","phone":"98765 43210","city":"Jabalpur","about":"Kids art"}');

do $$ begin
  begin
    perform public.admin_host_drafts();
    raise exception 'FAIL a non-owner listed unfinished host forms';
  exception when raise_exception then
    if sqlerrm <> 'not_owner' then raise; end if;
  end;
  begin
    perform 1 from public.host_signup_drafts;
    raise exception 'FAIL the drafts table can be read directly';
  exception when insufficient_privilege then null;
  end;
  raise notice 'PASS only the owner sees unfinished host forms';
end $$;

reset role;

update public.profiles set is_owner = true where id = '22222222-2222-2222-2222-222222222222';

set role authenticated;

select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

do $$
declare d jsonb;
begin
  select x into d from jsonb_array_elements(public.admin_host_drafts()) x where x ->> 'profile_id' = '33333333-3333-3333-3333-333333333333';
  if d is null or d ->> 'name' <> 'Meera Art Studio' or d ->> 'phone' <> '9876543210' or d ->> 'email' is null then
    raise exception 'FAIL unfinished host form wrong: %', d;
  end if;
  perform public.admin_host_draft_note('33333333-3333-3333-3333-333333333333', 'Was not sure about the fee. Will finish tomorrow.');
  select x into d from jsonb_array_elements(public.admin_host_drafts()) x where x ->> 'profile_id' = '33333333-3333-3333-3333-333333333333';
  if d ->> 'called_at' is null or d ->> 'call_note' not like 'Was not sure%' then raise exception 'FAIL call note not saved'; end if;
  perform public.admin_change_event_type('eeeeeeee-0000-0000-0000-00000000a7a1', 'Meetups');
  if (select kind::text || category from public.events where id = 'eeeeeeee-0000-0000-0000-00000000a7a1') <> 'eventMeetups' then raise exception 'FAIL owner could not change the type'; end if;
  raise notice 'PASS the owner sees who left the host form, notes the call, and can change a live event''s type';
end $$;

reset role;

-- finishing the form (a host profile) removes the draft
insert into public.hosts (id, profile_id, slug, public_name, city) values
  ('aaaaaaaa-0000-0000-0000-00000000a7a0', '33333333-3333-3333-3333-333333333333', 'meera-art-9t', 'Meera Art Studio', 'Jabalpur');

do $$ begin
  if exists (select 1 from public.host_signup_drafts where profile_id = '33333333-3333-3333-3333-333333333333') then raise exception 'FAIL draft kept after the host profile was made'; end if;
  raise notice 'PASS the unfinished form is cleared once the host profile is created';
end $$;

delete from public.hosts where id = 'aaaaaaaa-0000-0000-0000-00000000a7a0';

delete from public.events where id in ('eeeeeeee-0000-0000-0000-00000000a7a1', 'eeeeeeee-0000-0000-0000-00000000a7a2');

update public.profiles set is_owner = false where id = '22222222-2222-2222-2222-222222222222';

select set_config('request.jwt.claim.sub', '', false);
