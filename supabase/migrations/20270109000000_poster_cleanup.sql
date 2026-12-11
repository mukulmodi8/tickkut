-- Poster files of deleted drafts (found 2026-12-11): delete_draft() removes the event first, after which the Storage
-- rules of 20270107000000_event_posters.sql (event's host only) no longer let the host delete its poster file, so it
-- stayed behind. Now whoever uploaded a poster file can always list and delete it, as well as the event's host.
-- Skipped where there is no Storage (the local test database). Safe to run again.

do $$
begin
  if not exists (select 1 from pg_namespace where nspname = 'storage') then return; end if;
  execute 'drop policy if exists "posters: host removes" on storage.objects';
  execute 'drop policy if exists "posters: host lists" on storage.objects';
  execute $p$create policy "posters: host removes" on storage.objects for delete to authenticated
    using (bucket_id = 'posters' and (owner_id = auth.uid()::text or public.owns_event((storage.foldername(name))[1])))$p$;
  execute $p$create policy "posters: host lists" on storage.objects for select to authenticated
    using (bucket_id = 'posters' and (owner_id = auth.uid()::text or public.owns_event((storage.foldername(name))[1])))$p$;
end $$;
