-- Checks for 20261226000000_host_instagram.sql. Runs after 9j-been-before-check.sql.
-- Host aaaa..0001 (Asha, approved) belongs to 1111..; 2222.. is someone else.

set role authenticated;

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

update public.hosts set instagram = 'mitti.studio' where profile_id = auth.uid();

do $$ begin
  begin
    update public.hosts set instagram = 'not a name' where profile_id = auth.uid();
    raise exception 'FAIL a bad Instagram username was saved';
  exception when check_violation then null; end;
  raise notice 'PASS hosts can save their Instagram username, and bad ones are refused';
end $$;

select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

update public.hosts set instagram = 'hacked' where id = 'aaaaaaaa-0000-0000-0000-000000000001';

reset role;

set role anon;

do $$ begin
  if (select instagram from public.host_cards where slug = (select slug from public.hosts where id = 'aaaaaaaa-0000-0000-0000-000000000001')) is distinct from 'mitti.studio' then
    raise exception 'FAIL visitors do not see the host''s Instagram (or someone else changed it)';
  end if;
  raise notice 'PASS visitors see the host''s Instagram, and only the host can change it';
end $$;

reset role;
