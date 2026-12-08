-- The /admin "remove sample data" button (admin_remove_sample_data in 20261227000000_super_admin.sql), run on the loaded
-- sample data. 96-sample-removed-check.sql then checks nothing is left; remove-sample-data.sql runs after it (no-op).
-- d100... is the owner made in 9l-super-admin-check.sql.

set role authenticated;

select set_config('request.jwt.claim.sub', 'd1000000-0000-0000-0000-000000000000', false);

do $$
declare c jsonb := public.admin_sample_counts();
begin
  if (c ->> 'hosts')::int <> 5 or (c ->> 'events')::int < 10 then raise exception 'FAIL sample counts look wrong: %', c; end if;
  begin
    perform public.admin_remove_sample_data('yes');
    raise exception 'FAIL sample data removed without the confirm words';
  exception when raise_exception then
    if sqlerrm <> 'confirm_required' then raise; end if;
  end;
  c := public.admin_remove_sample_data('REMOVE SAMPLE DATA');
  if (c ->> 'hosts')::int <> 5 then raise exception 'FAIL wrong removal counts: %', c; end if;
  if (public.admin_sample_counts() ->> 'accounts')::int <> 0 then raise exception 'FAIL sample accounts left after removal'; end if;
  if not exists (select 1 from public.hosts where slug = 'asha-studio') then raise exception 'FAIL a real host was removed'; end if;
  raise notice 'PASS the owner can remove the sample data from /admin, after typing the confirm words';
end $$;

reset role;

select set_config('request.jwt.claim.sub', '', false);
