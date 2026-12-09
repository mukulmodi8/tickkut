-- Checks for 20261218000000_booking_emails.sql (and the QR picture from 20261231000000_ticket_qr.sql). Runs after 9f-unverified-hosts-check.sql.
-- Guest 3333 (g2@example.com) books free tickets on Asha's (approved) event; host 1111 calls a date off.

reset role;

-- start from an empty outbox (bookings in earlier checks wrote emails too)
delete from public.email_outbox;

insert into public.events (id, code, slug, host_id, title, kind, category, city, area, venue_name, status, privacy, max_per_booking) values
  ('eeeeeeee-0000-0000-0000-0000000009a0', 'mail9gcd', 'mail-test-9g', 'aaaaaaaa-0000-0000-0000-000000000001', 'Clay <Basics>', 'workshop', 'Art & Craft', 'Jabalpur', 'Napier Town', 'Mitti Studio', 'published', 'public', 4);

insert into public.sessions (id, event_id, starts_at, capacity) values
  ('5e550000-0000-0000-0000-0000000009a1', 'eeeeeeee-0000-0000-0000-0000000009a0', now() + interval '5 days', 20),
  ('5e550000-0000-0000-0000-0000000009a2', 'eeeeeeee-0000-0000-0000-0000000009a0', (((now() at time zone 'Asia/Kolkata')::date + 1) + time '18:00') at time zone 'Asia/Kolkata', 20);

insert into public.tiers (id, event_id, name, price_paise) values
  ('7e000000-0000-0000-0000-0000000009a0', 'eeeeeeee-0000-0000-0000-0000000009a0', 'Free', 0);

set role authenticated;

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

select public.start_booking('5e550000-0000-0000-0000-0000000009a1', '[{"tier_id":"7e000000-0000-0000-0000-0000000009a0","qty":2}]', '{}', null, 'v1');

select public.start_booking('5e550000-0000-0000-0000-0000000009a2', '[{"tier_id":"7e000000-0000-0000-0000-0000000009a0","qty":1}]', '{}', null, 'v1');

do $$ begin
  begin
    perform 1 from public.email_outbox;
    raise exception 'FAIL a guest can read the email outbox';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.queue_reminders();
    raise exception 'FAIL a guest can run the reminder job';
  exception when insufficient_privilege then null;
  end;
  raise notice 'PASS guests cannot read or run the email jobs';
end $$;

reset role;

-- no Resend key in Vault yet: the email waits unsent, the booking still went through
do $$
declare o public.email_outbox%rowtype;
begin
  select * into o from public.email_outbox where kind = 'confirmed' and booking_id = (select id from public.bookings where session_id = '5e550000-0000-0000-0000-0000000009a1');
  if not found then raise exception 'FAIL no confirmation email written'; end if;
  if o.to_email <> 'g2@example.com' or o.subject <> 'Your ticket: Clay <Basics>' or o.request_id is not null or o.tries <> 0 then
    raise exception 'FAIL confirmation email wrong: % % % %', o.to_email, o.subject, o.request_id, o.tries;
  end if;
  if o.body_text not like 'Hi Meera,%' or o.body_text not like '%Tickets: 2 × Free%' or o.body_text not like '%Mitti Studio, Napier Town, Jabalpur%'
     or o.body_text not like '%Entry code: ' || (select entry_code from public.bookings where id = o.booking_id) || '%' or o.body_text like '%Paid:%' then
    raise exception 'FAIL confirmation text wrong: %', o.body_text;
  end if;
  if o.body_html not like '%Clay &lt;Basics&gt;%' or o.body_html like '%<Basics>%' then raise exception 'FAIL html not escaped'; end if;
  raise notice 'PASS free booking writes one confirmation email with the ticket details';
  if o.body_html not like '%<img src="' || coalesce((select site_url from public.app_settings limit 1), '?') || '/q/' || (select entry_code from public.bookings where id = o.booking_id) || '.png"%'
     or o.body_text not like '%Show the QR code or entry code at the door.%' then
    raise exception 'FAIL confirmation email has no QR picture: %', o.body_html;
  end if;
  raise notice 'PASS the confirmation email shows the entry code as a QR picture';
end $$;

-- a key but no pg_net: still no error, nothing marked as tried
insert into vault.decrypted_secrets (name, decrypted_secret) values ('resend_api_key', 're_test_local');

do $$ begin
  perform public.send_pending_emails();
  if exists (select 1 from public.email_outbox where tries > 0 or request_id is not null) then raise exception 'FAIL marked as sent without pg_net'; end if;
  raise notice 'PASS missing pg_net never breaks anything';
end $$;

-- stand-in for pg_net
create schema net;

create table net._http_response (id bigint primary key, status_code int, created timestamptz not null default now());

create table net.sent (id bigint generated always as identity primary key, url text, body jsonb, headers jsonb);

create function net.http_post(url text, body jsonb default '{}', params jsonb default '{}', headers jsonb default '{}', timeout_milliseconds int default 5000)
returns bigint language sql as $$ insert into net.sent (url, body, headers) values (url, body, headers) returning id; $$;

do $$
declare s net.sent%rowtype;
begin
  if public.send_pending_emails() <> 2 then raise exception 'FAIL pending emails not sent'; end if;
  select * into s from net.sent order by id limit 1;
  if s.url <> 'https://api.resend.com/emails' or s.headers ->> 'Authorization' <> 'Bearer re_test_local'
     or s.body ->> 'from' <> 'Tickkut <hello@tickkut.com>' or s.body -> 'to' <> '["g2@example.com"]'::jsonb then
    raise exception 'FAIL Resend request wrong: % %', s.url, s.body;
  end if;
  if exists (select 1 from public.email_outbox where request_id is null or tries <> 1) then raise exception 'FAIL outbox not updated'; end if;
  raise notice 'PASS waiting emails go to Resend once the key and pg_net are there';
end $$;

-- Resend answers: 200 for the first, 500 for the second (retried, at most 3 tries)
insert into net._http_response (id, status_code) select request_id, case when id = (select min(id) from public.email_outbox) then 200 else 500 end from public.email_outbox;

do $$ begin
  perform public.send_pending_emails();
  if (select sent_at from public.email_outbox order by id limit 1) is null then raise exception 'FAIL 200 not marked sent'; end if;
  if (select tries from public.email_outbox order by id desc limit 1) <> 2 or (select count(*) from net.sent) <> 3 then raise exception 'FAIL 500 not retried'; end if;
  raise notice 'PASS sent emails are marked, failed ones are tried again';
end $$;

-- new emails now go out straight away; no doubles
do $$
declare n int;
begin
  n := (select count(*) from net.sent);
  update public.bookings set status = 'confirmed' where session_id = '5e550000-0000-0000-0000-0000000009a1';
  if (select count(*) from public.email_outbox where kind = 'confirmed') <> 2 or (select count(*) from net.sent) <> n then raise exception 'FAIL confirmation sent twice'; end if;
  if public.queue_reminders() <> 1 then raise exception 'FAIL reminder not queued for tomorrow'; end if;
  if public.queue_reminders() <> 0 then raise exception 'FAIL reminder queued twice'; end if;
  if not exists (select 1 from public.email_outbox o join public.bookings b on b.id = o.booking_id
                 where o.kind = 'reminder' and b.session_id = '5e550000-0000-0000-0000-0000000009a2' and o.subject = 'Tomorrow: Clay <Basics>' and o.request_id is not null) then
    raise exception 'FAIL reminder not for tomorrow''s date or not sent at once';
  end if;
  raise notice 'PASS one reminder per booking, only for dates tomorrow, sent at once';
end $$;

-- 20261220: the Where line does not repeat the area or city that the full address already has
insert into public.event_secrets (event_id, full_address) values ('eeeeeeee-0000-0000-0000-0000000009a0', 'Near Gate 2, napier town, Jabalpur');

delete from public.email_outbox where kind = 'reminder';

do $$ begin
  perform public.queue_booking_email((select id from public.bookings where session_id = '5e550000-0000-0000-0000-0000000009a2'), 'reminder');
  if (select body_text from public.email_outbox where kind = 'reminder') not like '%Where: Mitti Studio, Near Gate 2, napier town, Jabalpur' || chr(10) || '%' then
    raise exception 'FAIL where line: %', (select body_text from public.email_outbox where kind = 'reminder');
  end if;
  raise notice 'PASS the address line does not repeat the area or city';
end $$;

set role authenticated;

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

select public.cancel_date('5e550000-0000-0000-0000-0000000009a1');

reset role;

do $$ begin
  if not exists (select 1 from public.email_outbox o join public.bookings b on b.id = o.booking_id
                 where o.kind = 'cancelled' and b.session_id = '5e550000-0000-0000-0000-0000000009a1' and o.subject like 'Called off: Clay <Basics>, %'
                   and o.body_text like '%called off this date%' and o.body_text not like '%Entry code%') then
    raise exception 'FAIL no cancellation email';
  end if;
  if (select status from public.bookings where session_id = '5e550000-0000-0000-0000-0000000009a1') <> 'cancelled' then raise exception 'FAIL booking not cancelled'; end if;
  raise notice 'PASS calling off a date emails its booked guests';
end $$;

-- 20261219: an unsent "confirmed"/"reminder" email for a booking that is no longer confirmed is skipped, not sent
insert into public.email_outbox (booking_id, kind, to_email, subject, body_text, body_html)
select id, 'reminder', 'g2@example.com', 'stale', 'stale', 'stale' from public.bookings where session_id = '5e550000-0000-0000-0000-0000000009a1';

do $$
declare n int := (select count(*) from net.sent);
begin
  perform public.send_pending_emails();
  if (select status_code from public.email_outbox where subject = 'stale') is distinct from 0 or (select count(*) from net.sent) <> n then
    raise exception 'FAIL email for a cancelled booking was sent';
  end if;
  raise notice 'PASS emails for bookings that are no longer confirmed are skipped';
end $$;

delete from public.bookings where event_id = 'eeeeeeee-0000-0000-0000-0000000009a0';

delete from public.events where id = 'eeeeeeee-0000-0000-0000-0000000009a0';

drop schema net cascade;

delete from vault.decrypted_secrets where name = 'resend_api_key';
