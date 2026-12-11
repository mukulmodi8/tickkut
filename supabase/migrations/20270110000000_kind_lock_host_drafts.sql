-- 1. Workshop or local event is fixed once an event is live.
--    events_kind_lock(): a host cannot change an event's kind once it has left draft (coming soon, on sale, over or
--    cancelled) or has any booking. Owners still can, with admin_change_event_type(), which picks a category of the
--    other kind and logs the change.
-- 2. Unfinished host sign-ups.
--    host_signup_drafts: what a signed-in person has typed in the "Become a host" form, saved as they type
--    (save_host_draft()), so the team can call people who left before finishing. Deleted when the host profile is
--    created, by the owner, or 90 days after the last change. The form tells people it is saved.
--    admin_host_drafts() lists them for /admin; admin_host_draft_note() records the call and the reason given;
--    admin_host_draft_remove() deletes one.
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

create function public.events_kind_lock() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.kind is distinct from old.kind and not public.is_owner()
     and (old.status <> 'draft' or exists (select 1 from public.bookings b where b.event_id = old.id)) then
    raise exception 'kind_locked';
  end if;
  return new;
end;
$$;

create trigger events_kind_lock before update of kind on public.events
  for each row execute function public.events_kind_lock();

create function public.admin_change_event_type(p_event uuid, p_category text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_kind public.event_kind;
  v_old public.events%rowtype;
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  select kind into v_kind from public.categories where name = p_category;
  if not found then raise exception 'bad_category'; end if;
  select * into v_old from public.events where id = p_event for update;
  if not found then raise exception 'not_found'; end if;
  if v_old.kind = v_kind and v_old.category = p_category then return; end if;
  update public.events set kind = v_kind, category = p_category where id = p_event;
  perform public.admin_note('event_type', p_event::text, jsonb_build_object('from', v_old.kind || ' · ' || v_old.category, 'to', v_kind || ' · ' || p_category));
end;
$$;

create table public.host_signup_drafts (
  profile_id uuid primary key references public.profiles (id) on delete cascade,
  name text not null default '' check (length(name) <= 60),
  phone text not null default '' check (phone ~ '^[0-9]{0,10}$'),
  city text not null default '' check (length(city) <= 40),
  instagram text not null default '' check (length(instagram) <= 80),
  about text not null default '' check (length(about) <= 1000),
  started_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  called_at timestamptz,
  call_note text not null default '' check (length(call_note) <= 500)
);

alter table public.host_signup_drafts enable row level security;

create function public.save_host_draft(p jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_me uuid := auth.uid();
begin
  if v_me is null then raise exception 'not_signed_in'; end if;
  if exists (select 1 from public.hosts where profile_id = v_me) then return; end if;
  delete from public.host_signup_drafts where updated_at < now() - interval '90 days';
  insert into public.host_signup_drafts as d (profile_id, name, phone, city, instagram, about)
  values (v_me,
    left(trim(coalesce(p ->> 'name', '')), 60),
    left(regexp_replace(regexp_replace(coalesce(p ->> 'phone', ''), '[^0-9]', '', 'g'), '^91(?=[0-9]{10}$)', ''), 10),
    left(trim(coalesce(p ->> 'city', '')), 40),
    left(trim(coalesce(p ->> 'instagram', '')), 80),
    left(trim(coalesce(p ->> 'about', '')), 1000))
  on conflict (profile_id) do update set name = excluded.name, phone = excluded.phone, city = excluded.city,
    instagram = excluded.instagram, about = excluded.about, updated_at = now();
end;
$$;

create function public.host_drafts_clear() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  delete from public.host_signup_drafts where profile_id = new.profile_id;
  return new;
end;
$$;

create trigger hosts_clear_draft after insert on public.hosts
  for each row execute function public.host_drafts_clear();

create function public.admin_host_drafts() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'profile_id', d.profile_id, 'name', d.name, 'phone', d.phone, 'city', d.city, 'instagram', d.instagram, 'about', d.about,
      'started_at', d.started_at, 'updated_at', d.updated_at, 'called_at', d.called_at, 'call_note', d.call_note,
      'account_name', p.full_name, 'email', p.email, 'account_phone', p.phone) order by d.called_at nulls first, d.updated_at desc)
    from public.host_signup_drafts d
    join public.profiles p on p.id = d.profile_id
    where not exists (select 1 from public.hosts h where h.profile_id = d.profile_id)), '[]'::jsonb);
end;
$$;

create function public.admin_host_draft_note(p_profile uuid, p_note text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  if length(trim(coalesce(p_note, ''))) > 500 then raise exception 'too_long'; end if;
  update public.host_signup_drafts set called_at = now(), call_note = trim(coalesce(p_note, '')) where profile_id = p_profile;
  if not found then raise exception 'not_found'; end if;
  perform public.admin_note('host_draft_call', p_profile::text, jsonb_build_object('note', trim(coalesce(p_note, ''))));
end;
$$;

create function public.admin_host_draft_remove(p_profile uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  delete from public.host_signup_drafts where profile_id = p_profile;
  if not found then raise exception 'not_found'; end if;
  perform public.admin_note('host_draft_remove', p_profile::text);
end;
$$;

revoke execute on function public.events_kind_lock(), public.host_drafts_clear(), public.admin_change_event_type(uuid, text),
  public.save_host_draft(jsonb), public.admin_host_drafts(), public.admin_host_draft_note(uuid, text), public.admin_host_draft_remove(uuid) from public, anon;

grant execute on function public.admin_change_event_type(uuid, text), public.save_host_draft(jsonb), public.admin_host_drafts(),
  public.admin_host_draft_note(uuid, text), public.admin_host_draft_remove(uuid) to authenticated;
