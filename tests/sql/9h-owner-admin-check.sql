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

update public.profiles set is_owner = false where id = '22222222-2222-2222-2222-222222222222';

delete from public.hosts where id = 'aaaaaaaa-0000-0000-0000-0000000009b0';

delete from auth.users where id = '77777777-7777-7777-7777-777777777777';
