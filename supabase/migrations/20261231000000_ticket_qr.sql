-- Ticket QR codes: the booking email now shows a QR picture of the entry code (served by the site at /q/<code>.png)
-- above the code itself, and tells the guest to show the QR code or entry code at the door. The host's door scanner
-- (Door check-in page) reads the code from it and calls check_in() as before. Nothing else changed from
-- 20261220000000_email_address_dedupe.sql.
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

create or replace function public.queue_booking_email(p_booking uuid, p_kind text) returns void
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
  v_where := concat_ws(', ',
    case when position(lower(trim(coalesce(r.venue_name, ''))) in lower(coalesce(r.full_address, ''))) = 0 or trim(coalesce(r.full_address, '')) = '' then nullif(trim(r.venue_name), '') end,
    nullif(trim(r.full_address), ''),
    case when position(lower(trim(coalesce(r.area, ''))) in lower(concat_ws(', ', r.venue_name, r.full_address))) = 0 then nullif(trim(r.area), '') end,
    case when position(lower(trim(r.city)) in lower(concat_ws(', ', r.venue_name, r.full_address))) = 0 then r.city end);
  if p_kind = 'confirmed' then
    v_subject := 'Your ticket: ' || r.title;
    v_intro := 'You are booked. Show the QR code or entry code at the door.';
  elsif p_kind = 'reminder' then
    v_subject := 'Tomorrow: ' || r.title;
    v_intro := 'A reminder that your event is tomorrow. Show the QR code or entry code at the door.';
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
      || case when p_kind <> 'cancelled' then '<p style="margin:12px 0 4px"><img src="' || html_escape(v_site) || '/q/' || html_escape(r.entry_code) || '.png" width="180" height="180" alt="QR code for entry code ' || html_escape(r.entry_code) || '" style="display:block;border:0"></p>'
        || '<p style="font-size:26px;font-weight:bold;letter-spacing:3px;margin:4px 0 12px">' || html_escape(r.entry_code) || '</p>' else '' end
      || '<p>' || (select string_agg(html_escape(l), '<br>') from unnest(v_lines) l) || '</p>'
      || '<p><a href="' || html_escape(v_site) || '/bookings" style="color:#e11d48">See your bookings</a></p><p>Tickkut</p></div>')
  on conflict (booking_id, kind) do nothing
  returning id into v_id;
  if v_id is not null then perform public.send_outbox_email(v_id); end if;
end;
$$;

revoke execute on function public.queue_booking_email(uuid, text) from public, anon, authenticated;
