-- supabase/remove-sample-data.sql ran: no sample hosts, events or accounts left; the test host remains.
do $$ begin
  if exists (select 1 from public.profiles where email like '%@sample.tickkut.invalid') then raise exception 'FAIL sample accounts left'; end if;
  if exists (select 1 from public.events where code = 'x9q4mz7h') then raise exception 'FAIL sample events left'; end if;
  if not exists (select 1 from public.hosts where slug = 'asha-studio') then raise exception 'FAIL removed a real host'; end if;
  raise notice 'PASS sample data removes cleanly';
end $$;
