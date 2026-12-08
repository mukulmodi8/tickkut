-- Checks for 20261227000000_super_admin.sql. Runs after 9k-host-instagram-check.sql.
-- d100... = the owner made here (the only owner), 1111 = host Asha (not owner), 2222 = guest.
-- Event ..0d11 (Asha, published) has a date with a paid and a free booking; event ..0d12 has a confirmed booking.

reset role;

insert into auth.users (id, email, raw_user_meta_data) values ('d1000000-0000-0000-0000-000000000000', 'owner-9l@example.com', '{"full_name":"Owner"}');

update public.profiles set is_owner = true where id = 'd1000000-0000-0000-0000-000000000000';

insert into public.events (id, code, slug, host_id, title, kind, category, city, area, status, privacy, max_per_booking) values
  ('eeeeeeee-0000-0000-0000-000000000d11', 'sadmin9l1', 'super-admin-9l1', 'aaaaaaaa-0000-0000-0000-000000000001', 'Admin Test One', 'event', 'Meetups', 'Jabalpur', 'Civil Lines', 'published', 'public', 5),
  ('eeeeeeee-0000-0000-0000-000000000d12', 'sadmin9l2', 'super-admin-9l2', 'aaaaaaaa-0000-0000-0000-000000000001', 'Admin Test Two', 'event', 'Meetups', 'Jabalpur', 'Civil Lines', 'published', 'public', 5);

insert into public.sessions (id, event_id, starts_at, capacity) values
  ('5e550000-0000-0000-0000-000000000d11', 'eeeeeeee-0000-0000-0000-000000000d11', now() + interval '5 days', 20),
  ('5e550000-0000-0000-0000-000000000d12', 'eeeeeeee-0000-0000-0000-000000000d12', now() + interval '6 days', 20);

insert into public.tiers (id, event_id, name, price_paise) values
  ('7e000000-0000-0000-0000-000000000d11', 'eeeeeeee-0000-0000-0000-000000000d11', 'Paid', 50000),
  ('7e000000-0000-0000-0000-000000000d12', 'eeeeeeee-0000-0000-0000-000000000d12', 'Free', 0);

insert into public.bookings (id, entry_code, event_id, session_id, user_id, guest_name, guest_phone, guest_email, status, ticket_paise, fee_paise, terms_version, paid_at) values
  ('b0000000-0000-0000-0000-000000000d11', 'SA9LP1', 'eeeeeeee-0000-0000-0000-000000000d11', '5e550000-0000-0000-0000-000000000d11', '22222222-2222-2222-2222-222222222222', 'Payal', '+919811111111', 'payal-9l@example.com', 'confirmed', 50000, 6200, 'v1', now()),
  ('b0000000-0000-0000-0000-000000000d12', 'SA9LF2', 'eeeeeeee-0000-0000-0000-000000000d11', '5e550000-0000-0000-0000-000000000d11', '22222222-2222-2222-2222-222222222222', 'Farhan', null, 'farhan-9l@example.com', 'confirmed', 0, 0, 'v1', null),
  ('b0000000-0000-0000-0000-000000000d13', 'SA9LF3', 'eeeeeeee-0000-0000-0000-000000000d12', '5e550000-0000-0000-0000-000000000d12', '22222222-2222-2222-2222-222222222222', 'Gita', '+919822222222', 'gita-9l@example.com', 'confirmed', 0, 0, 'v1', null);

insert into public.booking_items (booking_id, tier_id, qty, unit_paise) values
  ('b0000000-0000-0000-0000-000000000d11', '7e000000-0000-0000-0000-000000000d11', 1, 50000),
  ('b0000000-0000-0000-0000-000000000d12', '7e000000-0000-0000-0000-000000000d11', 1, 0),
  ('b0000000-0000-0000-0000-000000000d13', '7e000000-0000-0000-0000-000000000d12', 1, 0);

-- ---------- nobody else may use it ----------

set role anon;

do $$ begin
  begin
    perform public.admin_overview();
    raise exception 'FAIL anon can call admin_overview';
  exception when insufficient_privilege then null;
  end;
  begin
    perform 1 from public.admin_log;
    raise exception 'FAIL anon can read the admin log';
  exception when insufficient_privilege then null;
  end;
  raise notice 'PASS signed-out visitors cannot use the super admin functions or read the log';
end $$;

reset role;

set role authenticated;

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$
declare f text;
begin
  foreach f in array array['select public.admin_overview()', 'select public.admin_bookings(''SA9LP1'')', 'select public.admin_users()',
    'select public.admin_update_settings(''{"hold_minutes": 30}'')', 'select public.admin_set_owner(''11111111-1111-1111-1111-111111111111'', true)',
    'select public.admin_cancel_date(''5e550000-0000-0000-0000-000000000d11'')', 'select public.admin_remove_sample_data(''REMOVE SAMPLE DATA'')',
    'select public.admin_set_user_phone(''22222222-2222-2222-2222-222222222222'', ''bad'')', 'select public.admin_log_list()'] loop
    begin
      execute f;
      raise exception 'FAIL a non-owner ran: %', f;
    exception when raise_exception then
      if sqlerrm <> 'not_owner' then raise exception 'FAIL % gave % instead of not_owner', f, sqlerrm; end if;
    end;
  end loop;
  begin
    perform 1 from public.admin_log;
    raise exception 'FAIL a signed-in user can read the admin log';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.admin_note('x', 'y');
    raise exception 'FAIL a signed-in user can write to the admin log';
  exception when insufficient_privilege then null;
  end;
  raise notice 'PASS signed-in non-owners are refused by every super admin function and cannot read or write the log';
end $$;

-- ---------- the owner ----------

select set_config('request.jwt.claim.sub', 'd1000000-0000-0000-0000-000000000000', false);

do $$
declare j jsonb := public.admin_overview();
begin
  if (j -> 'hosts' ->> 'approved')::int < 1 or (j -> 'bookings' ->> 'confirmed')::int < 3 or (j ->> 'owners')::int <> 1 then
    raise exception 'FAIL overview counts look wrong: %', j;
  end if;
  raise notice 'PASS the owner sees the overview counts';
end $$;

do $$ begin
  perform public.admin_update_host('aaaaaaaa-0000-0000-0000-000000000001', '{"about": "Edited by owner", "instagram": "@Mitti.Studio", "phone": "98765 43210"}');
  if (select about from public.hosts where id = 'aaaaaaaa-0000-0000-0000-000000000001') <> 'Edited by owner'
     or (select instagram from public.hosts where id = 'aaaaaaaa-0000-0000-0000-000000000001') <> 'mitti.studio'
     or (select phone from public.host_contacts where host_id = 'aaaaaaaa-0000-0000-0000-000000000001') <> '+919876543210' then
    raise exception 'FAIL host edit did not save';
  end if;
  -- a host's phone is required (20261229000000_profile_edit.sql): it can be changed, not removed
  begin
    perform public.admin_update_host('aaaaaaaa-0000-0000-0000-000000000001', '{"about": "Not saved", "phone": ""}');
    raise exception 'FAIL a host phone was removed';
  exception when raise_exception then
    if sqlerrm <> 'phone_required' then raise; end if;
  end;
  if (select phone from public.host_contacts where host_id = 'aaaaaaaa-0000-0000-0000-000000000001') <> '+919876543210'
     or (select about from public.hosts where id = 'aaaaaaaa-0000-0000-0000-000000000001') <> 'Edited by owner' then
    raise exception 'FAIL a refused phone removal changed the host';
  end if;
  begin
    perform public.admin_update_host('aaaaaaaa-0000-0000-0000-000000000001', '{"phone": "12345"}');
    raise exception 'FAIL a bad phone was saved';
  exception when raise_exception then
    if sqlerrm <> 'bad_phone' then raise; end if;
  end;
  begin
    perform public.admin_update_host('aaaaaaaa-0000-0000-0000-000000000001', '{"city": "Atlantis"}');
    raise exception 'FAIL an unknown city was saved';
  exception when raise_exception then
    if sqlerrm <> 'bad_city' then raise; end if;
  end;
  raise notice 'PASS the owner can edit a host, change their phone (never remove it); bad phones and cities are refused';
end $$;

do $$ begin
  perform public.admin_update_event('eeeeeeee-0000-0000-0000-000000000d11', '{"title": "Admin   Test  Renamed"}');
  if (select title from public.events where id = 'eeeeeeee-0000-0000-0000-000000000d11') <> 'Admin Test Renamed' then raise exception 'FAIL event title not saved'; end if;
  begin
    perform public.admin_update_event('eeeeeeee-0000-0000-0000-000000000d11', '{"category": "Photography"}');
    raise exception 'FAIL a workshop category was put on an event';
  exception when raise_exception then
    if sqlerrm <> 'bad_category' then raise; end if;
  end;
  begin
    perform public.admin_set_event_status('eeeeeeee-0000-0000-0000-000000000d12', 'draft');
    raise exception 'FAIL an event with tickets was hidden';
  exception when raise_exception then
    if sqlerrm <> 'has_bookings' then raise; end if;
  end;
  raise notice 'PASS the owner can edit an event; it cannot be hidden while guests hold tickets';
end $$;

do $$
declare n int;
begin
  n := public.admin_cancel_date('5e550000-0000-0000-0000-000000000d11');
  if n <> 1 then raise exception 'FAIL expected 1 refund due, got %', n; end if;
  if (select cancelled_at from public.sessions where id = '5e550000-0000-0000-0000-000000000d11') is null then raise exception 'FAIL date not called off'; end if;
  if exists (select 1 from public.bookings where session_id = '5e550000-0000-0000-0000-000000000d11' and status <> 'cancelled') then raise exception 'FAIL bookings not cancelled'; end if;
  if not (public.admin_bookings('SA9LP1') -> 0 -> 'emails' @> '[{"kind": "cancelled"}]' and public.admin_bookings('SA9LF2') -> 0 -> 'emails' @> '[{"kind": "cancelled"}]') then
    raise exception 'FAIL guests did not get the called-off email';
  end if;
  if (public.admin_bookings(null, 'refund_due') -> 0 ->> 'entry_code') <> 'SA9LP1' then raise exception 'FAIL paid booking not listed as refund due'; end if;
  begin
    perform public.admin_mark_refunded('b0000000-0000-0000-0000-000000000d11', 999999);
    raise exception 'FAIL refund larger than the payment accepted';
  exception when raise_exception then
    if sqlerrm <> 'bad_amount' then raise; end if;
  end;
  begin
    perform public.admin_mark_refunded('b0000000-0000-0000-0000-000000000d12', 100);
    raise exception 'FAIL a free booking was marked refunded';
  exception when raise_exception then
    if sqlerrm <> 'not_paid' then raise; end if;
  end;
  perform public.admin_mark_refunded('b0000000-0000-0000-0000-000000000d11', 56200);
  if (select status::text || refunded_paise from public.bookings where id = 'b0000000-0000-0000-0000-000000000d11') <> 'refunded56200' then raise exception 'FAIL refund not recorded'; end if;
  raise notice 'PASS the owner can call off a date with paid tickets (guests emailed, paid ones refund due) and record a refund';
end $$;

do $$ begin
  perform public.admin_set_booking_phone('b0000000-0000-0000-0000-000000000d13', '9833333333');
  if (select guest_phone from public.bookings where id = 'b0000000-0000-0000-0000-000000000d13') <> '+919833333333' then raise exception 'FAIL booking phone not changed'; end if;
  perform public.admin_set_booking_phone('b0000000-0000-0000-0000-000000000d13', '');
  if (select guest_phone from public.bookings where id = 'b0000000-0000-0000-0000-000000000d13') is not null then raise exception 'FAIL booking phone not removed'; end if;
  perform public.admin_resend_email('b0000000-0000-0000-0000-000000000d13', 'confirmed');
  if not (public.admin_bookings('SA9LF3') -> 0 -> 'emails' @> '[{"kind": "confirmed"}]') then raise exception 'FAIL email not queued again'; end if;
  begin
    perform public.admin_resend_email('b0000000-0000-0000-0000-000000000d12', 'confirmed');
    raise exception 'FAIL a ticket email was resent for a cancelled booking';
  exception when raise_exception then
    if sqlerrm <> 'not_confirmed' then raise; end if;
  end;
  if (public.admin_bookings('SA9LF3') -> 0 ->> 'entry_code') <> 'SA9LF3' or jsonb_array_length(public.admin_bookings('gita-9l')) <> 1 then
    raise exception 'FAIL booking search';
  end if;
  raise notice 'PASS the owner can find bookings, change or remove the guest phone, and resend the ticket email';
end $$;

do $$ begin
  begin
    perform public.admin_cancel_booking('b0000000-0000-0000-0000-000000000d12');
    raise exception 'FAIL a cancelled booking was cancelled again';
  exception when raise_exception then
    if sqlerrm <> 'not_cancellable' then raise; end if;
  end;
  if public.admin_set_event_status('eeeeeeee-0000-0000-0000-000000000d12', 'cancelled') <> 0 then raise exception 'FAIL free event cancel counted refunds'; end if;
  if (select status from public.events where id = 'eeeeeeee-0000-0000-0000-000000000d12') <> 'cancelled'
     or (select status from public.bookings where id = 'b0000000-0000-0000-0000-000000000d13') <> 'cancelled' then
    raise exception 'FAIL whole event not cancelled';
  end if;
  raise notice 'PASS the owner can cancel a whole event, which calls off its dates';
end $$;

do $$ begin
  perform public.admin_set_user_phone('22222222-2222-2222-2222-222222222222', '+91 98444 44444');
  if (select contact_phone from public.profiles where id = '22222222-2222-2222-2222-222222222222') <> '+919844444444' then raise exception 'FAIL saved booking number not changed'; end if;
  perform public.admin_set_user_phone('22222222-2222-2222-2222-222222222222', null);
  if (select contact_phone from public.profiles where id = '22222222-2222-2222-2222-222222222222') is not null then raise exception 'FAIL saved booking number not removed'; end if;
  if jsonb_array_length(public.admin_users('owner-9l')) <> 1 then raise exception 'FAIL people search'; end if;
  raise notice 'PASS the owner can change and remove a person''s saved booking number';
end $$;

do $$ begin
  begin
    perform public.admin_set_owner('d1000000-0000-0000-0000-000000000000', false);
    raise exception 'FAIL the last owner removed themselves';
  exception when raise_exception then
    if sqlerrm <> 'last_owner' then raise; end if;
  end;
  perform public.admin_set_owner('22222222-2222-2222-2222-222222222222', true);
  if not (select is_owner from public.profiles where id = '22222222-2222-2222-2222-222222222222') then raise exception 'FAIL owner not added'; end if;
  perform public.admin_set_owner('22222222-2222-2222-2222-222222222222', false);
  if (select is_owner from public.profiles where id = '22222222-2222-2222-2222-222222222222') then raise exception 'FAIL owner not removed'; end if;
  raise notice 'PASS the owner can add and remove owners, but never the last one';
end $$;

do $$ begin
  perform public.admin_update_settings('{"hold_minutes": 20, "email_from": "Tickkut <hello@tickkut.com>"}');
  if (select hold_minutes from public.app_settings) <> 20 then raise exception 'FAIL setting not saved'; end if;
  begin
    perform public.admin_update_settings('{"hold_minutes": 2}');
    raise exception 'FAIL an out-of-range setting was saved';
  exception when raise_exception then
    if sqlerrm <> 'bad_setting:hold_minutes' then raise; end if;
  end;
  begin
    perform public.admin_update_settings('{"is_owner": true}');
    raise exception 'FAIL an unknown setting was accepted';
  exception when raise_exception then
    if sqlerrm <> 'unknown_setting' then raise; end if;
  end;
  begin
    perform public.admin_update_settings('{"fee_floor_paise": 20000}');
    raise exception 'FAIL fee floor above the fee maximum was saved';
  exception when raise_exception then
    if sqlerrm <> 'bad_setting:fee_order' then raise; end if;
  end;
  begin
    perform public.admin_update_settings('{"site_url": "http://evil.example"}');
    raise exception 'FAIL a non-https site address was saved';
  exception when raise_exception then
    if sqlerrm <> 'bad_setting:site_url' then raise; end if;
  end;
  perform public.admin_update_settings('{"hold_minutes": 15}');
  raise notice 'PASS settings change only within safe ranges';
end $$;

do $$ begin
  perform public.admin_save_category(null, 'Test Cat 9l', 'event', '🧪', 99, false);
  perform public.admin_save_category('Meetups', 'Meetups and More', 'event', '🤝', 7, false);
  if (select category from public.events where id = 'eeeeeeee-0000-0000-0000-000000000d11') <> 'Meetups and More' then raise exception 'FAIL events did not follow a renamed category'; end if;
  perform public.admin_save_category('Meetups and More', 'Meetups', 'event', '🤝', 7, false);
  begin
    perform public.admin_save_category('Meetups', 'Meetups', 'workshop', '🤝', 7, false);
    raise exception 'FAIL the kind of a used category changed';
  exception when raise_exception then
    if sqlerrm <> 'in_use' then raise; end if;
  end;
  begin
    perform public.admin_delete_category('Meetups');
    raise exception 'FAIL a used category was deleted';
  exception when raise_exception then
    if sqlerrm <> 'in_use' then raise; end if;
  end;
  perform public.admin_save_category('Test Cat 9l', 'Test Cat 9l', 'event', '🧪', 99, true);
  if not exists (select 1 from public.categories where name = 'Test Cat 9l') then raise exception 'FAIL owner cannot see a hidden category'; end if;
  raise notice 'PASS the owner can add, rename (events follow) and hide categories; used ones stay';
end $$;

reset role;

select set_config('request.jwt.claim.sub', '', false);

set role anon;

do $$ begin
  if exists (select 1 from public.categories where name = 'Test Cat 9l') then raise exception 'FAIL visitors see a hidden category'; end if;
  if not exists (select 1 from public.categories where name = 'Meetups') then raise exception 'FAIL visitors lost a shown category'; end if;
  raise notice 'PASS hidden categories drop out of the lists everyone else reads';
end $$;

reset role;

set role authenticated;

select set_config('request.jwt.claim.sub', 'd1000000-0000-0000-0000-000000000000', false);

do $$ begin
  perform public.admin_delete_category('Test Cat 9l');
  if exists (select 1 from public.categories where name = 'Test Cat 9l') then raise exception 'FAIL unused category not deleted'; end if;
  if jsonb_array_length(public.admin_log_list()) < 10 then raise exception 'FAIL admin changes not logged'; end if;
  raise notice 'PASS unused categories can be deleted, and every change is in the admin log';
end $$;

reset role;

do $$ begin
  if exists (select 1 from public.admin_log where details::text ~ '[6-9][0-9]{9}') then raise exception 'FAIL a phone number was written to the admin log'; end if;
  if not exists (select 1 from public.admin_log where action = 'host_edit' and details::text like '%phone changed%') then raise exception 'FAIL phone change not logged'; end if;
  raise notice 'PASS the admin log says a phone changed or was removed, never the number';
end $$;

update public.hosts set about = '', instagram = 'mitti.studio' where id = 'aaaaaaaa-0000-0000-0000-000000000001';

delete from public.bookings where id in ('b0000000-0000-0000-0000-000000000d11', 'b0000000-0000-0000-0000-000000000d12', 'b0000000-0000-0000-0000-000000000d13');

delete from public.events where id in ('eeeeeeee-0000-0000-0000-000000000d11', 'eeeeeeee-0000-0000-0000-000000000d12');

select set_config('request.jwt.claim.sub', '', false);
