-- Photo posters (decided 2026-12-11): a host uploads a poster picture for an event; without one the drawn poster stays.
-- The browser crops the picture to 4:5, shrinks it to 1080 x 1350 WebP and uploads it to the public Storage bucket
-- "posters" at <event id>/<timestamp>.webp, then set_poster() stores that path in events.poster_path (the app turns
-- it into the public address). Only the event's own host can upload, replace or remove files in its folder, and
-- poster_path can only change through set_poster(), which accepts only a path in that event's folder.
-- Safe to run again. Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

-- true when the signed-in user is the (active) host of this event; takes text so Storage folder names can be passed as is
create or replace function public.owns_event(p_event text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.events e join public.hosts h on h.id = e.host_id
                 where e.id::text = p_event and h.profile_id = auth.uid() and h.status not in ('paused', 'closed'));
$$;

revoke execute on function public.owns_event(text) from public, anon;

grant execute on function public.owns_event(text) to authenticated;

-- Sets (or with null removes) an event's poster. Returns the old path, so the app can delete the old file.
create or replace function public.set_poster(p_event uuid, p_path text) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_old text;
  v_status text;
begin
  if not public.owns_event(p_event::text) then raise exception 'not_found'; end if;
  select poster_path, status into v_old, v_status from public.events where id = p_event for update;
  if v_status in ('ended', 'cancelled') then raise exception 'event_closed'; end if;
  if p_path is not null and p_path !~ ('^' || p_event::text || '/[0-9]{10,16}\.webp$') then raise exception 'bad_poster'; end if;
  update public.events set poster_path = p_path where id = p_event;
  return v_old;
end;
$$;

revoke execute on function public.set_poster(uuid, text) from public, anon;

grant execute on function public.set_poster(uuid, text) to authenticated;

-- poster_path no longer changes directly (it could point anywhere); set_poster() is the only way
revoke update (poster_path) on public.events from authenticated;

revoke insert (poster_path) on public.events from authenticated;

-- The bucket and its rules. Skipped where there is no Storage (the local test database).
do $$
begin
  if not exists (select 1 from pg_namespace where nspname = 'storage') then return; end if;
  insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values ('posters', 'posters', true, 1048576, array['image/webp'])
  on conflict (id) do update set public = true, file_size_limit = 1048576, allowed_mime_types = array['image/webp'];
  execute 'drop policy if exists "posters: host uploads" on storage.objects';
  execute 'drop policy if exists "posters: host replaces" on storage.objects';
  execute 'drop policy if exists "posters: host removes" on storage.objects';
  execute 'drop policy if exists "posters: host lists" on storage.objects';
  execute $p$create policy "posters: host uploads" on storage.objects for insert to authenticated
    with check (bucket_id = 'posters' and public.owns_event((storage.foldername(name))[1]))$p$;
  execute $p$create policy "posters: host replaces" on storage.objects for update to authenticated
    using (bucket_id = 'posters' and public.owns_event((storage.foldername(name))[1]))$p$;
  execute $p$create policy "posters: host removes" on storage.objects for delete to authenticated
    using (bucket_id = 'posters' and public.owns_event((storage.foldername(name))[1]))$p$;
  -- Storage needs this one too before it deletes a file (everyone else reads posters by their public address)
  execute $p$create policy "posters: host lists" on storage.objects for select to authenticated
    using (bucket_id = 'posters' and public.owns_event((storage.foldername(name))[1]))$p$;
end $$;
