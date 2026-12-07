-- Checks for 20261221000000_owner_admin.sql. Runs after 9g-booking-emails-check.sql.
-- 1111 = host Asha (not owner), 2222 = guest (made owner here), new pending host 7777 with a typed phone.

reset role;

insert into auth.users (id, email, raw_user_meta_data) values ('77777777-7777-7777-7777-777777777777', 'new-host-9h@example.com', '{"full_name":"Neha"}');

insert into public.hosts (id, profile_id, slug, public_name, city) values
  ('aaaaaaaa-0000-0000-0000-0000000009b0', '77777777-7777-7777-7777-777777777777', 'neha-crafts-9h', 'Neha Crafts', 'Jabalpur');

insert into public.host_contacts (host_id, phone) values ('aaaaaaaa-0000-0000-0000-0000000009b0', '+919812345678');

set role anon;

do $$ begin
  begin
    perform public.admin_hosts();
    raise exception 'FAIL anon can call admin_hosts';
  exception when insufficient_privilege then null;
  end;
  raise notice 'PASS signed-out visitors cannot call the owner functions';
end $$;

reset role;

set role authenticated;

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$ begin
  if public.admin_hosts() is not null then raise exception 'FAIL a non-owner sees the host list'; end if;
  begin
    perform public.admin_set_host_status('aaaaaaaa-0000-0000-0000-0000000009b0', 'approved');
    raise exception 'FAIL a non-owner approved a host';
  exception when raise_exception then
    if sqlerrm <> 'not_owner' then raise; end if;
  end;
  raise notice 'PASS non-owners cannot see or approve hosts';
end $$;

reset role;

update public.profiles set is_owner = true where id = '22222222-2222-2222-2222-222222222222';

set role authenticated;

select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

do $$
declare j jsonb := public.admin_hosts();
begin
  if j -> 0 ->> 'slug' <> 'neha-crafts-9h' or j -> 0 ->> 'phone' <> '+919812345678' or j -> 0 ->> 'email' <> 'new-host-9h@example.com' or j -> 0 ->> 'status' <> 'pending' then
    raise exception 'FAIL pending host not first with phone: %', j -> 0;
  end if;
  perform public.admin_set_host_status('aaaaaaaa-0000-0000-0000-0000000009b0', 'approved');
  if (select status from public.hosts where id = 'aaaaaaaa-0000-0000-0000-0000000009b0') <> 'approved'
     or (select verified_at from public.hosts where id = 'aaaaaaaa-0000-0000-0000-0000000009b0') is null then
    raise exception 'FAIL approve did not work';
  end if;
  perform public.admin_set_host_status('aaaaaaaa-0000-0000-0000-0000000009b0', 'paused');
  if (select status from public.hosts where id = 'aaaaaaaa-0000-0000-0000-0000000009b0') <> 'paused'
     or (select verified_at from public.hosts where id = 'aaaaaaaa-0000-0000-0000-0000000009b0') is null then
    raise exception 'FAIL pause did not work';
  end if;
  begin
    perform public.admin_set_host_status('aaaaaaaa-0000-0000-0000-0000000009b0', 'deleted');
    raise exception 'FAIL bad status accepted';
  exception when raise_exception then
    if sqlerrm <> 'bad_status' then raise; end if;
  end;
  raise notice 'PASS the owner sees pending hosts first with their phone, and can approve and pause them';
end $$;

reset role;

-- 20261222: the owner can open the page of an unchecked host's event (on sale), others cannot; drafts stay hidden
update public.hosts set status = 'pending' where id = 'aaaaaaaa-0000-0000-0000-0000000009b0';

insert into public.events (id, code, slug, host_id, title, kind, category, city, area, status, privacy, max_per_booking) values
  ('eeeeeeee-0000-0000-0000-0000000009b1', 'neha9hon', 'neha-on-sale-9h', 'aaaaaaaa-0000-0000-0000-0000000009b0', 'Neha Live', 'workshop', 'Art & Craft', 'Jabalpur', 'Civil Lines', 'published', 'link_only', 2),
  ('eeeeeeee-0000-0000-0000-0000000009b2', 'neha9hdr', 'neha-draft-9h', 'aaaaaaaa-0000-0000-0000-0000000009b0', 'Neha Draft', 'workshop', 'Art & Craft', 'Jabalpur', 'Civil Lines', 'draft', 'public', 2);

insert into public.sessions (event_id, starts_at, capacity) values ('eeeeeeee-0000-0000-0000-0000000009b1', now() + interval '4 days', 10);

set role authenticated;

do $$ begin
  if public.event_detail(p_code => 'neha9hon') is null then raise exception 'FAIL owner cannot open an unchecked host event'; end if;
  if public.event_detail(p_code => 'neha9hdr') is not null then raise exception 'FAIL owner sees a draft as an event page'; end if;
  if public.admin_hosts() -> 0 -> 'events' -> 0 ->> 'code' is null then raise exception 'FAIL admin_hosts has no event code'; end if;
  raise notice 'PASS the owner can open unchecked hosts'' events from /admin (not drafts)';
end $$;

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$ begin
  if public.event_detail(p_code => 'neha9hon') is not null then raise exception 'FAIL non-owner sees an unchecked host event'; end if;
  raise notice 'PASS others still cannot see unchecked hosts'' events';
end $$;

reset role;

delete from public.events where host_id = 'aaaaaaaa-0000-0000-0000-0000000009b0';

-- 20261222: the nightly clean-up deletes booking emails older than personal_data_days
insert into public.email_outbox (booking_id, kind, to_email, subject, body_text, body_html, created_at)
select id, 'reminder', 'old@example.com', 'old', 'old', 'old', now() - interval '100 days' from public.bookings order by created_at limit 1;

insert into public.email_outbox (booking_id, kind, to_email, subject, body_text, body_html)
select id, 'reminder', 'new@example.com', 'new', 'new', 'new' from public.bookings order by created_at desc limit 1;

do $$ begin
  perform public.purge_personal_data();
  if exists (select 1 from public.email_outbox where subject = 'old') then raise exception 'FAIL old booking email kept'; end if;
  if not exists (select 1 from public.email_outbox where subject = 'new') then raise exception 'FAIL recent booking email deleted'; end if;
  raise notice 'PASS old booking emails are deleted with the other personal data';
end $$;

delete from public.email_outbox where subject = 'new';

update public.profiles set is_owner = false where id = '22222222-2222-2222-2222-222222222222';

delete from public.hosts where id = 'aaaaaaaa-0000-0000-0000-0000000009b0';

delete from auth.users where id = '77777777-7777-7777-7777-777777777777';
