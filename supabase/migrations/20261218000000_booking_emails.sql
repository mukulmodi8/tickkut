-- Booking emails through Resend, sent by the database (decided 2026-12-07, in place of WhatsApp messages).
-- Three emails: "confirmed" (free booking, or a paid one once payment is confirmed), "reminder" (the evening before the
-- date) and "cancelled" (the host called off the date). Each is written to email_outbox once per booking (no doubles)
-- and posted to Resend with pg_net. Needs, in Supabase (see supabase/email-setup.sql): the pg_net extension, a Vault secret
-- named resend_api_key, and two pg_cron jobs (retry + reminders). Until those exist the emails wait in email_outbox
-- unsent; bookings never fail because of email.
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

alter table public.app_settings
  add column email_from text not null default 'Tickkut <hello@tickkut.com>',
  add column site_url text not null default 'https://tickkut.com';

create table public.email_outbox (
  id bigint generated always as identity primary key,
  booking_id uuid not null references public.bookings (id) on delete cascade,
  kind text not null check (kind in ('confirmed', 'reminder', 'cancelled')),
  to_email text not null,
  subject text not null,
  body_text text not null,
  body_html text not null,
  tries int not null default 0,
  request_id bigint,              -- pg_net request; its reply lands in net._http_response
  status_code int,                -- Resend's answer (2xx = sent)
  created_at timestamptz not null default now(),
  sent_at timestamptz,
  unique (booking_id, kind)
);

alter table public.email_outbox enable row level security;

revoke all on public.email_outbox from public, anon, authenticated;

create function public.html_escape(p text) returns text
language sql immutable set search_path = public as $$
  select replace(replace(replace(replace(coalesce(p, ''), '&', '&amp;'), '<', '&lt;'), '>', '&gt;'), '"', '&quot;');
$$;

-- Posts one outbox email to Resend. Does nothing (and never raises) when pg_net or the Vault key is missing.
create function public.send_outbox_email(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_o public.email_outbox%rowtype;
  v_key text;
  v_from text;
begin
  select * into v_o from public.email_outbox where id = p_id and sent_at is null and request_id is null and tries < 3 for update skip locked;
  if not found then return; end if;
  select decrypted_secret into v_key from vault.decrypted_secrets where name = 'resend_api_key' order by created_at desc limit 1;
  if coalesce(v_key, '') = '' then return; end if;
  select email_from into v_from from public.app_settings limit 1;
  begin
    update public.email_outbox set tries = tries + 1, request_id = net.http_post(
      url => 'https://api.resend.com/emails',
      body => jsonb_build_object('from', v_from, 'to', jsonb_build_array(v_o.to_email), 'subject', v_o.subject,
        'text', v_o.body_text, 'html', v_o.body_html),
      headers => jsonb_build_object('Authorization', 'Bearer ' || v_key, 'Content-Type', 'application/json'),
      timeout_milliseconds => 10000)
    where id = p_id;
  exception when others then
    raise warning 'booking email % not sent: %', p_id, sqlerrm;
  end;
end;
$$;

-- Writes one booking email (once per booking and kind) and tries to send it straight away.
create function public.queue_booking_email(p_booking uuid, p_kind text) returns void
language plpgsql security definer set search_path = public as $$
declare
  r record;
  v_site text;
  v_when text;
  v_where text;
  v_lines text[];
  v_subject text;
  v_intro text;
  v_id bigint;
begin
  select b.entry_code, b.total_paise, b.ticket_paise, b.fee_paise, coalesce(nullif(b.guest_email, ''), p.email) as email,
         coalesce(nullif(split_part(trim(coalesce(b.guest_name, p.full_name, '')), ' ', 1), ''), 'there') as first_name,
         e.title, e.venue_name, e.area, e.city, sec.full_address, sec.map_link, s.starts_at,
         (select string_agg(bi.qty || ' × ' || t.name, ', ' order by t.sort) from public.booking_items bi join public.tiers t on t.id = bi.tier_id where bi.booking_id = b.id) as items
    into r
  from public.bookings b
  join public.events e on e.id = b.event_id
  join public.sessions s on s.id = b.session_id
  left join public.profiles p on p.id = b.user_id
  left join public.event_secrets sec on sec.event_id = e.id
  where b.id = p_booking;
  if not found or coalesce(r.email, '') !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or r.email ~* '\.invalid$' then return; end if;
  select site_url into v_site from public.app_settings limit 1;
  v_when := to_char(r.starts_at at time zone 'Asia/Kolkata', 'FMDay, FMDD FMMonth YYYY, FMHH12:MI AM');
  v_where := concat_ws(', ', nullif(r.venue_name, ''), nullif(r.full_address, ''), nullif(r.area, ''), r.city);
  if p_kind = 'confirmed' then
    v_subject := 'Your ticket: ' || r.title;
    v_intro := 'You are booked. Show your entry code at the door.';
  elsif p_kind = 'reminder' then
    v_subject := 'Tomorrow: ' || r.title;
    v_intro := 'A reminder that your event is tomorrow. Show your entry code at the door.';
  else
    v_subject := 'Called off: ' || r.title || ', ' || to_char(r.starts_at at time zone 'Asia/Kolkata', 'FMDD FMMon');
    v_intro := 'Sorry, the host has called off this date, so your booking is cancelled. Nothing more to do on your side.';
  end if;
  v_lines := array['Event: ' || r.title, 'When: ' || v_when, 'Where: ' || v_where];
  if p_kind <> 'cancelled' then
    if coalesce(r.map_link, '') <> '' then v_lines := v_lines || ('Map: ' || r.map_link); end if;
    v_lines := v_lines || ('Tickets: ' || coalesce(r.items, '')) || ('Entry code: ' || r.entry_code);
    if r.total_paise > 0 then
      v_lines := v_lines || ('Paid: ₹' || to_char(r.total_paise / 100.0, 'FM9999990.00') || ' (tickets ₹' || to_char(r.ticket_paise / 100.0, 'FM9999990.00')
        || ' + convenience fee ₹' || to_char(r.fee_paise / 100.0, 'FM9999990.00') || ')');
    end if;
  end if;
  insert into public.email_outbox (booking_id, kind, to_email, subject, body_text, body_html)
  values (p_booking, p_kind, r.email, v_subject,
    'Hi ' || r.first_name || ',' || chr(10) || chr(10) || v_intro || chr(10) || chr(10) || array_to_string(v_lines, chr(10)) || chr(10) || chr(10)
      || 'Your bookings: ' || v_site || '/bookings' || chr(10) || chr(10) || 'Tickkut',
    '<div style="font-family:Arial,sans-serif;font-size:15px;line-height:1.5;color:#1f1f1f">'
      || '<p>Hi ' || html_escape(r.first_name) || ',</p><p>' || html_escape(v_intro) || '</p>'
      || case when p_kind <> 'cancelled' then '<p style="font-size:26px;font-weight:bold;letter-spacing:3px;margin:12px 0">' || html_escape(r.entry_code) || '</p>' else '' end
      || '<p>' || (select string_agg(html_escape(l), '<br>') from unnest(v_lines) l) || '</p>'
      || '<p><a href="' || html_escape(v_site) || '/bookings" style="color:#e11d48">See your bookings</a></p><p>Tickkut</p></div>')
  on conflict (booking_id, kind) do nothing
  returning id into v_id;
  if v_id is not null then perform public.send_outbox_email(v_id); end if;
end;
$$;

-- "confirmed": whenever a booking becomes confirmed (free booking at once, paid booking after payment).
create function public.booking_confirmed_email() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'confirmed' and (tg_op = 'INSERT' or old.status is distinct from 'confirmed') then
    begin
      perform public.queue_booking_email(new.id, 'confirmed');
    exception when others then
      raise warning 'confirmation email for % not written: %', new.id, sqlerrm;
    end;
  end if;
  return null;
end;
$$;

-- Deferred to the end of the transaction, so the booking's ticket lines (booking_items) are in place.
create constraint trigger bookings_confirmed_email after insert or update of status on public.bookings
  deferrable initially deferred for each row execute function public.booking_confirmed_email();

-- "cancelled": the host calls off a date (cancel_date sets cancelled_at before it cancels the bookings).
create function public.session_cancelled_email() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.cancelled_at is null and new.cancelled_at is not null then
    begin
      perform public.queue_booking_email(b.id, 'cancelled') from public.bookings b where b.session_id = new.id and b.status = 'confirmed';
    exception when others then
      raise warning 'cancellation emails for % not written: %', new.id, sqlerrm;
    end;
  end if;
  return null;
end;
$$;

create trigger sessions_cancelled_email after update of cancelled_at on public.sessions
  for each row execute function public.session_cancelled_email();

-- "reminder": run each evening (pg_cron) for every confirmed booking on a date that starts tomorrow, India time.
create function public.queue_reminders() returns int
language plpgsql security definer set search_path = public as $$
declare
  v_n int := 0;
  v_b uuid;
begin
  for v_b in
    select b.id from public.bookings b join public.sessions s on s.id = b.session_id
    where b.status = 'confirmed' and s.cancelled_at is null
      and (s.starts_at at time zone 'Asia/Kolkata')::date = (now() at time zone 'Asia/Kolkata')::date + 1
      and not exists (select 1 from public.email_outbox o where o.booking_id = b.id and o.kind = 'reminder')
  loop
    perform public.queue_booking_email(v_b, 'reminder');
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;

-- Retry (pg_cron, every 10 minutes): reads Resend's answers, frees failed sends for another try (3 tries in all)
-- and sends what is still waiting, for up to 2 days.
create function public.send_pending_emails() returns int
language plpgsql security definer set search_path = public as $$
declare
  v_n int := 0;
  v_id bigint;
begin
  begin
    update public.email_outbox o set status_code = r.status_code,
      sent_at = case when r.status_code between 200 and 299 then coalesce(o.sent_at, r.created) end,
      request_id = case when r.status_code between 200 and 299 then o.request_id end
    from net._http_response r
    where r.id = o.request_id and o.sent_at is null;
  exception when others then
    raise warning 'could not read pg_net replies: %', sqlerrm;
  end;
  update public.email_outbox set request_id = null
  where sent_at is null and request_id is not null and created_at < now() - interval '1 hour';
  for v_id in
    select id from public.email_outbox where sent_at is null and request_id is null and tries < 3 and created_at > now() - interval '2 days' order by id limit 100
  loop
    perform public.send_outbox_email(v_id);
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;

revoke execute on function public.send_outbox_email(bigint), public.queue_booking_email(uuid, text), public.queue_reminders(),
  public.send_pending_emails(), public.booking_confirmed_email(), public.session_cancelled_email() from public, anon, authenticated;
