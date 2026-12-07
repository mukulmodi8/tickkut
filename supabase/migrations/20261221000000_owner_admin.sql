-- Owner page /admin (decided 2026-12-07): the owner sees every host with the mobile number they gave and approves,
-- pauses or rejects them, instead of editing tables in Supabase. Only profiles.is_owner = true can use these.
-- Set it once for your own account: update profiles set is_owner = true where email = 'you@example.com';
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

-- Every host, pending ones first (oldest first, so nobody waits too long), then the rest by newest. Null for non-owners.
create function public.admin_hosts() returns jsonb
language sql stable security definer set search_path = public as $$
  select case when public.is_owner() then coalesce((
    select jsonb_agg(x.j order by x.pending desc, case when x.pending then x.created_at end asc, x.created_at desc)
    from (
      select h.status = 'pending' as pending, h.created_at, jsonb_build_object(
        'id', h.id, 'slug', h.slug, 'name', h.public_name, 'city', h.city, 'about', h.about, 'status', h.status,
        'created_at', h.created_at, 'verified_at', h.verified_at,
        'phone', coalesce(c.phone, p.phone), 'email', p.email, 'account_name', p.full_name,
        'events', coalesce((select jsonb_agg(jsonb_build_object('title', e.title, 'slug', e.slug, 'status', e.status) order by e.created_at desc)
                            from public.events e where e.host_id = h.id), '[]'::jsonb)) as j
      from public.hosts h
      join public.profiles p on p.id = h.profile_id
      left join public.host_contacts c on c.host_id = h.id
      order by h.created_at desc
      limit 300
    ) x), '[]'::jsonb) end;
$$;

-- approved (verified: events show to guests), paused (events hidden, can be approved again), closed (rejected),
-- pending (back to unchecked). verified_at keeps the first approval time.
create function public.admin_set_host_status(p_host uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  if p_status not in ('approved', 'paused', 'closed', 'pending') then raise exception 'bad_status'; end if;
  update public.hosts set status = p_status::public.host_status,
    verified_at = case when p_status = 'approved' then coalesce(verified_at, now()) else verified_at end
  where id = p_host;
  if not found then raise exception 'not_found'; end if;
end;
$$;

revoke execute on function public.admin_hosts(), public.admin_set_host_status(uuid, text) from public, anon;

grant execute on function public.admin_hosts(), public.admin_set_host_status(uuid, text) to authenticated;
