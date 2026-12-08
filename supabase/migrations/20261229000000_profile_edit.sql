-- Edit my details (2026-12-09). Guests can change their name and booking number; hosts can change their page text,
-- Instagram, colours and contact phone. A host's contact phone is required: it can be changed, never removed, and an
-- event cannot go live (coming soon or published) while its host has no phone, so the owner can always reach them.
-- Every update names its rows (Supabase's safeupdate guard refuses an UPDATE or DELETE without a WHERE clause).
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

-- guests: the booking number (profiles.contact_phone) can be changed or removed on /account; full_name was already allowed
grant update (contact_phone) on public.profiles to authenticated;

-- hosts read and change their own contact phone; there is no delete grant, so it cannot be removed
create policy host_contacts_self_read on public.host_contacts for select to authenticated
  using (host_id = public.my_host_id());

create policy host_contacts_self_update on public.host_contacts for update to authenticated
  using (host_id = public.my_host_id()) with check (host_id = public.my_host_id());

grant update (phone) on public.host_contacts to authenticated;

-- An event goes live (coming soon or published) only when its host has a phone: a contact phone, or the SMS-verified
-- sign-in phone. Events already live stay live, and editing them is not blocked. save_event() always adds an event as a
-- draft first and then sets its status, so checking status changes covers every host. Sample data and the owner's own
-- inserts are not affected.
create function public.require_host_phone() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.status not in ('coming_soon', 'published') or old.status in ('coming_soon', 'published') then return new; end if;
  if exists (select 1 from public.host_contacts c where c.host_id = new.host_id)
     or exists (select 1 from public.hosts h join public.profiles p on p.id = h.profile_id where h.id = new.host_id and p.phone is not null) then
    return new;
  end if;
  raise exception 'host_phone_required';
end;
$$;

create trigger events_require_host_phone before update of status on public.events
  for each row execute function public.require_host_phone();

revoke execute on function public.require_host_phone() from public, anon, authenticated;

-- The owner can change a host's contact phone on /admin but no longer remove it ('' now fails with phone_required).
-- Same as in 20261227000000_super_admin.sql otherwise.
create or replace function public.admin_update_host(p_host uuid, p jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_h public.hosts%rowtype;
  v_ig text;
  v_phone text;
  v_changed text[] := '{}';
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  select * into v_h from public.hosts where id = p_host for update;
  if not found then raise exception 'not_found'; end if;
  if p ? 'name' then
    if coalesce(length(trim(p ->> 'name')), 0) not between 2 and 60 then raise exception 'bad_name'; end if;
    if trim(p ->> 'name') is distinct from v_h.public_name then v_h.public_name := trim(p ->> 'name'); v_changed := v_changed || 'name'::text; end if;
  end if;
  if p ? 'about' then
    if length(coalesce(p ->> 'about', '')) > 1000 then raise exception 'too_long'; end if;
    if trim(coalesce(p ->> 'about', '')) is distinct from v_h.about then v_h.about := trim(coalesce(p ->> 'about', '')); v_changed := v_changed || 'about'::text; end if;
  end if;
  if p ? 'city' then
    if not exists (select 1 from public.cities c where c.name = p ->> 'city') then raise exception 'bad_city'; end if;
    if p ->> 'city' is distinct from v_h.city then v_h.city := p ->> 'city'; v_changed := v_changed || 'city'::text; end if;
  end if;
  if p ? 'instagram' then
    v_ig := nullif(lower(regexp_replace(trim(coalesce(p ->> 'instagram', '')), '^(https?://(www\.)?instagram\.com/|@)', '')), '');
    v_ig := rtrim(v_ig, '/');
    if v_ig is not null and v_ig !~ '^[a-z0-9._]{1,30}$' then raise exception 'bad_instagram'; end if;
    if v_ig is distinct from v_h.instagram then v_h.instagram := v_ig; v_changed := v_changed || 'instagram'::text; end if;
  end if;
  update public.hosts set public_name = v_h.public_name, about = v_h.about, city = v_h.city, instagram = v_h.instagram where id = p_host;
  if p ? 'phone' then
    v_phone := public.admin_clean_phone(p ->> 'phone');
    if v_phone is null then
      raise exception 'phone_required';
    elsif v_phone is distinct from (select phone from public.host_contacts where host_id = p_host) then
      insert into public.host_contacts (host_id, phone) values (p_host, v_phone)
      on conflict (host_id) do update set phone = excluded.phone;
      v_changed := v_changed || 'phone changed'::text;
    end if;
  end if;
  if cardinality(v_changed) > 0 then
    perform public.admin_note('host_edit', p_host::text, jsonb_build_object('fields', to_jsonb(v_changed)));
  end if;
end;
$$;
