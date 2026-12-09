-- Checks for 20270102000000_ratings.sql. Runs after 9o-late-booking-check.sql, on its event 9a1 (host 1111 = Asha Studio):
-- 3333 (Meera Two) booked date A there. Here 2222 books too; only 3333 is checked in at the door. 2222 is an owner (9h).

set role authenticated;

select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

select public.start_booking('5e550000-0000-0000-0000-0000000009a1', '[{"tier_id":"7e000000-0000-0000-0000-0000000009a1","qty":1}]', '{}', null, 'v1');

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$
declare
  b uuid := (select (x ->> 'id')::uuid from jsonb_array_elements(public.my_bookings()) x where x -> 'event' ->> 'code' = 'late9acd');
begin
  if (select (x ->> 'can_rate')::boolean from jsonb_array_elements(public.my_bookings(b)) x) then raise exception 'FAIL can rate before check-in'; end if;
  begin
    perform public.rate_booking(b, 5);
    raise exception 'FAIL rated without being checked in';
  exception when raise_exception then if sqlerrm <> 'not_attended' then raise; end if; end;
  raise notice 'PASS a guest who was not checked in cannot rate';
end $$;

reset role;

update public.bookings set checked_in_count = 1, checked_in_at = now()
where session_id = '5e550000-0000-0000-0000-0000000009a1' and user_id = '33333333-3333-3333-3333-333333333333' and status = 'confirmed';

update public.profiles set is_owner = true where id = '22222222-2222-2222-2222-222222222222';

set role authenticated;

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$
declare
  b uuid := (select (x ->> 'id')::uuid from jsonb_array_elements(public.my_bookings()) x where x -> 'event' ->> 'code' = 'late9acd');
  m jsonb;
begin
  if not (select (x ->> 'can_rate')::boolean from jsonb_array_elements(public.my_bookings(b)) x) then raise exception 'FAIL cannot rate after check-in'; end if;
  begin perform public.rate_booking(b, 6);
    raise exception 'FAIL 6 stars were taken';
  exception when raise_exception then if sqlerrm <> 'bad_stars' then raise; end if; end;
  begin perform public.rate_booking(b, 4, array['Paid me to say this']);
    raise exception 'FAIL a made-up tag was taken';
  exception when raise_exception then if sqlerrm <> 'bad_tags' then raise; end if; end;
  begin perform public.rate_booking(b, 4, '{}', repeat('a', 501));
    raise exception 'FAIL a 501-character review was taken';
  exception when raise_exception then if sqlerrm <> 'too_long' then raise; end if; end;
  perform public.rate_booking(b, 2, array['Great venue'], 'meh');
  perform public.rate_booking(b, 5, array['Friendly host', 'Well organised', 'Friendly host'], '  Lovely evening  ');
  select x -> 'rating' into m from jsonb_array_elements(public.my_bookings(b)) x;
  if (m ->> 'stars')::int <> 5 or m ->> 'review' <> 'Lovely evening' or jsonb_array_length(m -> 'tags') <> 2 then
    raise exception 'FAIL rating not saved or not changed: %', m;
  end if;
  raise notice 'PASS a checked-in guest rates, and can change it; bad stars, tags and long reviews are refused';
end $$;

select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

do $$
declare
  mine uuid := (select (x ->> 'id')::uuid from jsonb_array_elements(public.my_bookings()) x where x -> 'event' ->> 'code' = 'late9acd');
begin
  begin perform public.rate_booking(mine, 1);
    raise exception 'FAIL rated without being checked in';
  exception when raise_exception then if sqlerrm <> 'not_attended' then raise; end if; end;
  begin perform public.rate_booking((select id from public.ratings limit 1), 1);
    raise exception 'FAIL rated a booking that is not theirs';
  exception when raise_exception then if sqlerrm <> 'not_found' then raise; end if; end;
  begin perform public.host_reply_rating((select id from public.ratings limit 1), 'Not my event');
    raise exception 'FAIL a stranger replied as the host';
  exception when raise_exception then if sqlerrm <> 'not_found' then raise; end if; end;
  raise notice 'PASS nobody rates another person''s booking or replies for another host';
end $$;

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$
declare
  h jsonb := public.host_ratings();
  r jsonb := h -> 'ratings' -> 0;
begin
  if (h ->> 'count')::int <> 1 or (h ->> 'avg')::numeric <> 5 or r ->> 'display_name' <> 'Meera T.' or r ->> 'event_title' <> 'Late Door Night' then
    raise exception 'FAIL host does not see the rating: %', h;
  end if;
  perform public.host_reply_rating((r ->> 'id')::uuid, 'Thank you for coming!');
  perform public.host_report_rating((r ->> 'id')::uuid);
  begin
    update public.ratings set hidden = true where id = (r ->> 'id')::uuid;
    if found then raise exception 'FAIL the host hid a rating'; end if;
  exception when insufficient_privilege then null; end;
  raise notice 'PASS the host sees ratings with the guest''s short name, replies and reports, but cannot hide them';
end $$;

reset role;

set role anon;

do $$
declare
  v jsonb := public.host_reviews('asha-studio');
begin
  if jsonb_array_length(v) <> 1 or v -> 0 ->> 'host_reply' <> 'Thank you for coming!' or v -> 0 ? 'user_id' or v -> 0 ? 'booking_id' then
    raise exception 'FAIL public reviews wrong: %', v;
  end if;
  begin
    perform public.rate_booking('00000000-0000-0000-0000-000000000000', 5);
    raise exception 'FAIL a visitor could call rate_booking';
  exception when insufficient_privilege then null; end;
  raise notice 'PASS visitors see the review and the host''s reply, never who wrote it, and cannot rate';
end $$;

reset role;

set role authenticated;

select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

do $$
declare
  a jsonb := public.admin_ratings();
begin
  if a -> 0 ->> 'reported_at' is null then raise exception 'FAIL the reported rating is not first for the owner'; end if;
  perform public.admin_set_rating_hidden((a -> 0 ->> 'id')::uuid, true);
  if jsonb_array_length(public.host_reviews('asha-studio')) <> 0 then raise exception 'FAIL a hidden rating still shows'; end if;
  if (select rating_count from public.host_cards where slug = 'asha-studio') <> 0 then raise exception 'FAIL a hidden rating still counts'; end if;
  perform public.admin_set_rating_hidden((a -> 0 ->> 'id')::uuid, false);
  if jsonb_array_length(public.host_reviews('asha-studio')) <> 1 then raise exception 'FAIL showing it again did not work'; end if;
  raise notice 'PASS the owner hides a reported rating and shows it again';
end $$;

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$ begin
  begin perform public.admin_set_rating_hidden((select id from public.ratings limit 1), true);
    raise exception 'FAIL a host used the owner tool';
  exception when raise_exception then if sqlerrm <> 'not_owner' then raise; end if; end;
  raise notice 'PASS hosts cannot use the owner tool';
end $$;

reset role;

-- the rating window: 14 days after the date, then closed
update public.sessions set starts_at = now() - interval '15 days' where id = '5e550000-0000-0000-0000-0000000009a1';

set role authenticated;

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$
declare
  b uuid := (select (x ->> 'id')::uuid from jsonb_array_elements(public.my_bookings()) x where x -> 'event' ->> 'code' = 'late9acd');
begin
  begin perform public.rate_booking(b, 1);
    raise exception 'FAIL rated 15 days after the date';
  exception when raise_exception then if sqlerrm <> 'rating_closed' then raise; end if; end;
  raise notice 'PASS ratings close 14 days after the date';
end $$;

reset role;

-- the "rate" email: the day after the date, once, only to checked-in guests who have not rated
update public.sessions set starts_at = date_trunc('day', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata' - interval '1 day' + interval '19 hours'
where id = '5e550000-0000-0000-0000-0000000009a1';

update public.bookings set checked_in_count = 1, checked_in_at = now()
where session_id = '5e550000-0000-0000-0000-0000000009a1' and user_id = '22222222-2222-2222-2222-222222222222' and status = 'confirmed';

do $$
declare
  two uuid := (select id from public.bookings where session_id = '5e550000-0000-0000-0000-0000000009a1' and user_id = '22222222-2222-2222-2222-222222222222' and status = 'confirmed');
  three uuid := (select id from public.bookings where session_id = '5e550000-0000-0000-0000-0000000009a1' and user_id = '33333333-3333-3333-3333-333333333333' and status = 'confirmed');
begin
  perform public.queue_reminders();
  perform public.queue_reminders();
  if (select count(*) from public.email_outbox where booking_id = two and kind = 'rate') <> 1 then raise exception 'FAIL no single rate email for the guest who has not rated'; end if;
  if exists (select 1 from public.email_outbox where booking_id = three and kind = 'rate') then raise exception 'FAIL a guest who already rated was asked again'; end if;
  if (select body_text from public.email_outbox where booking_id = two and kind = 'rate') not like '%/bookings#rate-' || two || '%' then
    raise exception 'FAIL the email does not link to the rating box';
  end if;
  raise notice 'PASS the day after, checked-in guests who have not rated get one "How was it?" email';
end $$;
