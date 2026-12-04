-- Enquiries from the website (2026-12-05): people in cities that are not live yet ask to list their events.
-- Anyone can send one through submit_enquiry() (checked and rate-limited); only the owner can read them
-- (Supabase Table Editor for now, the owner page in phase 6). Deleted after enquiry_keep_days (365).

alter table public.app_settings add column enquiry_keep_days int not null default 365;

create table public.enquiries (
  id uuid primary key default gen_random_uuid(),
  city text not null check (char_length(city) between 2 and 40),
  name text not null check (char_length(name) between 2 and 60),
  phone text check (phone ~ '^\+91[6-9][0-9]{9}$'),
  email text check (char_length(email) <= 120),
  hosts_what text not null check (char_length(hosts_what) between 2 and 120),
  message text check (char_length(message) <= 500),
  user_id uuid references public.profiles (id) on delete set null,
  consent_text text not null,
  handled_at timestamptz,
  created_at timestamptz not null default now(),
  check (phone is not null or email is not null)
);

create index enquiries_created on public.enquiries (created_at desc);

alter table public.enquiries enable row level security;

create policy enquiries_owner on public.enquiries for select to authenticated using (public.is_owner());

grant select on public.enquiries to authenticated;

-- Saves an enquiry. Phone: 10-digit Indian mobile (+91 added). At least a phone or an email.
-- Limits: 3 per phone or email per day, and 300 in total per hour (stops floods).
create function public.submit_enquiry(p_city text, p_name text, p_phone text, p_email text, p_hosts_what text,
  p_message text, p_consent_text text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_phone text := nullif(regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'), '');
  v_email text := nullif(lower(trim(coalesce(p_email, ''))), '');
begin
  if v_phone is not null and length(v_phone) = 12 and v_phone like '91%' then v_phone := substr(v_phone, 3); end if;
  if v_phone is not null and v_phone !~ '^[6-9][0-9]{9}$' then raise exception 'bad_phone'; end if;
  if v_email is not null and v_email !~ '^[^@\s]+@[^@\s]+\.[a-z]{2,}$' then raise exception 'bad_email'; end if;
  if v_phone is null and v_email is null then raise exception 'contact_required'; end if;
  if coalesce(length(trim(p_name)), 0) not between 2 and 60 or coalesce(length(trim(p_hosts_what)), 0) not between 2 and 120
     or coalesce(length(trim(p_city)), 0) not between 2 and 40 or length(coalesce(p_message, '')) > 500
     or coalesce(length(trim(p_consent_text)), 0) = 0 then
    raise exception 'bad_input';
  end if;
  if (select count(*) from public.enquiries where created_at > now() - interval '1 day'
        and ((v_phone is not null and phone = '+91' || v_phone) or (v_email is not null and email = v_email))) >= 3
     or (select count(*) from public.enquiries where created_at > now() - interval '1 hour') >= 300 then
    raise exception 'too_many';
  end if;
  insert into public.enquiries (city, name, phone, email, hosts_what, message, user_id, consent_text)
  values (trim(p_city), trim(p_name), case when v_phone is not null then '+91' || v_phone end, v_email, trim(p_hosts_what),
    nullif(trim(coalesce(p_message, '')), ''), auth.uid(), trim(p_consent_text));
end;
$$;

-- Daily clean-up: as before, plus old enquiries are deleted.
create or replace function public.purge_personal_data() returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from public.interest i using public.events e
  where e.id = i.event_id and not i.consent_similar and e.announced_at is not null
    and e.announced_at < now() - make_interval(days => public.setting_int('interest_keep_days'));
  update public.bookings b set guest_name = null, guest_phone = null, guest_email = null, answers = '{}'::jsonb
  from public.sessions s
  where s.id = b.session_id and (b.guest_name is not null or b.answers <> '{}'::jsonb)
    and s.starts_at < now() - make_interval(days => public.setting_int('personal_data_days'));
  update public.join_requests j set answers = '{}'::jsonb
  where j.answers <> '{}'::jsonb
    and coalesce((select max(s.starts_at) from public.sessions s where s.event_id = j.event_id), j.created_at)
        < now() - make_interval(days => public.setting_int('personal_data_days'));
  update public.bookings b set status = 'cancelled', cancelled_at = now()
  where b.status = 'pending' and not exists (select 1 from public.holds h where h.id = b.hold_id and h.expires_at > now());
  delete from public.holds where expires_at < now() - interval '1 hour';
  delete from public.enquiries where created_at < now() - make_interval(days => public.setting_int('enquiry_keep_days'));
end;
$$;

revoke execute on function public.submit_enquiry(text, text, text, text, text, text, text) from public;

grant execute on function public.submit_enquiry(text, text, text, text, text, text, text) to anon, authenticated;
