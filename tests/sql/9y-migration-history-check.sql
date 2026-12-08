-- The one-time marker (supabase/mark-existing-migrations.sql) ran twice above: it must record each listed file once,
-- and touch nothing else.
do $$ begin
  if (select count(*) from supabase_migrations.schema_migrations) <> 25 then raise exception 'FAIL marker did not record exactly 25 migrations'; end if;
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '20261226000000' and name = 'host_instagram') then
    raise exception 'FAIL newest migration not recorded';
  end if;
  raise notice 'PASS the one-time marker records the existing migrations once, and is safe to run again';
end $$;
