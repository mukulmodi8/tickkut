-- Checks for 20261229000000_profile_edit.sql. Runs after 9l-super-admin-check.sql.
-- Guests edit their own name and booking number; a host needs a phone before an event can go live.

reset role;

insert into auth.users (id, email, raw_user_meta_data) values ('9e9e9e9e-0000-0000-0000-000000000001', 'no-phone-9n@example.com', '{"full_name":"Tara"}');

insert into public.hosts (id, profile_id, slug, public_name, city) values
  ('aaaaaaaa-0000-0000-0000-0000000009e1', '9e9e9e9e-0000-0000-0000-000000000001', 'tara-pottery-9n', 'Tara Pottery', 'Jabalpur');

insert into public.events (id, code, slug, host_id, title, kind, category, city, area, status, privacy, max_per_booking) values
  ('eeeeeeee-0000-0000-0000-0000000009e1', 'phone9ncd', 'no-phone-9n', 'aaaaaaaa-0000-0000-0000-0000000009e1', 'No Phone Yet', 'event', 'Meetups', 'Jabalpur', 'Civil Lines', 'draft', 'public', 2);

do $$ begin
  begin
    update public.events set status = 'published' where id = 'eeeeeeee-0000-0000-0000-0000000009e1';
    raise exception 'FAIL an event went live while its host had no phone';
  exception when raise_exception then
    if sqlerrm <> 'host_phone_required' then raise; end if;
  end;
  begin
    update public.events set status = 'coming_soon' where id = 'eeeeeeee-0000-0000-0000-0000000009e1';
    raise exception 'FAIL an event was announced while its host had no phone';
  exception when raise_exception then
    if sqlerrm <> 'host_phone_required' then raise; end if;
  end;
  update public.events set status = 'cancelled' where id = 'eeeeeeee-0000-0000-0000-0000000009e1';
  update public.events set status = 'draft' where id = 'eeeeeeee-0000-0000-0000-0000000009e1';
  insert into public.host_contacts (host_id, phone) values ('aaaaaaaa-0000-0000-0000-0000000009e1', '+919811122233');
  update public.events set status = 'coming_soon' where id = 'eeeeeeee-0000-0000-0000-0000000009e1';
  update public.events set status = 'published' where id = 'eeeeeeee-0000-0000-0000-0000000009e1';
  -- an event already live stays live and can still be edited, even if the phone row is gone
  delete from public.host_contacts where host_id = 'aaaaaaaa-0000-0000-0000-0000000009e1';
  update public.events set status = 'published', title = 'Still Live' where id = 'eeeeeeee-0000-0000-0000-0000000009e1';
  insert into public.host_contacts (host_id, phone) values ('aaaaaaaa-0000-0000-0000-0000000009e1', '+919811122233');
  raise notice 'PASS an event goes live only when its host has a phone; live events stay editable';
end $$;

set role authenticated;

select set_config('request.jwt.claim.sub', '9e9e9e9e-0000-0000-0000-000000000001', false);

do $$ begin
  update public.profiles set full_name = 'Tara Sen', contact_phone = '+919822233344' where id = auth.uid();
  if (select full_name from public.profiles where id = auth.uid()) <> 'Tara Sen'
     or (select contact_phone from public.profiles where id = auth.uid()) <> '+919822233344' then
    raise exception 'FAIL a person could not change their name and booking number';
  end if;
  update public.profiles set contact_phone = null where id = auth.uid();
  if (select contact_phone from public.profiles where id = auth.uid()) is not null then raise exception 'FAIL booking number not removed'; end if;
  update public.profiles set full_name = 'Changed by someone else' where id = '22222222-2222-2222-2222-222222222222';
  begin
    update public.profiles set phone = '+919899999999' where id = auth.uid();
    raise exception 'FAIL a person changed their sign-in phone';
  exception when insufficient_privilege then null; end;
  update public.hosts set about = 'Clay classes on weekends', instagram = 'tara.pottery' where id = public.my_host_id();
  if (select about from public.hosts where id = public.my_host_id()) <> 'Clay classes on weekends' then raise exception 'FAIL a host could not edit their page'; end if;
  update public.host_contacts set phone = '+919833344455' where host_id = public.my_host_id();
  if (select phone from public.host_contacts where host_id = public.my_host_id()) <> '+919833344455' then raise exception 'FAIL a host could not change their phone'; end if;
  update public.host_contacts set phone = '+919833344400' where host_id <> public.my_host_id();
  begin
    delete from public.host_contacts where host_id = public.my_host_id();
    raise exception 'FAIL a host removed their phone';
  exception when insufficient_privilege then null; end;
  begin
    update public.host_contacts set phone = '' where host_id = public.my_host_id();
    raise exception 'FAIL a host blanked their phone';
  exception when check_violation then null; end;
  raise notice 'PASS people edit their own name and booking number; hosts edit their page and change (not remove) their phone';
end $$;

reset role;

do $$ begin
  if (select full_name from public.profiles where id = '22222222-2222-2222-2222-222222222222') = 'Changed by someone else' then raise exception 'FAIL someone changed another person''s name'; end if;
  if exists (select 1 from public.host_contacts where phone = '+919833344400') then raise exception 'FAIL a host changed another host''s phone'; end if;
  raise notice 'PASS nobody can change another person''s details';
end $$;

select set_config('request.jwt.claim.sub', '', false);
