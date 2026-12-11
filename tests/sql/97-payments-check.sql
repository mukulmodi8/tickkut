-- Phase 4 checks: Razorpay orders and payments (20261208000000_payments.sql). Runs after 94-audit-fixes-check.sql.
-- The local Vault stand-in holds the secret 'test_secret_for_local_checks' (00-supabase-stub.sql).
reset role;

-- test-only helper: signs like the site's server (order token) and like Razorpay (payment signature)
create function public.test_sign(p text) returns text language sql security definer set search_path = public as $$
  select public.hmac_hex(p, public.razorpay_secret());
$$;

grant execute on function public.test_sign(text) to authenticated;

insert into public.events (id, code, slug, host_id, title, kind, category, city, area, status, privacy, max_per_booking) values
  ('eeeeeeee-0000-0000-0000-000000000097', 'pay97code', 'pay-test', 'aaaaaaaa-0000-0000-0000-000000000001', 'Pay Test', 'workshop', 'Art & Craft', 'Jabalpur', 'Napier Town', 'published', 'public', 4);

insert into public.sessions (id, event_id, starts_at, capacity) values
  ('5e550000-0000-0000-0000-000000000097', 'eeeeeeee-0000-0000-0000-000000000097', now() + interval '7 days', 3);

insert into public.tiers (id, event_id, name, price_paise, sort) values
  ('7e000000-0000-0000-0000-000000000097', 'eeeeeeee-0000-0000-0000-000000000097', 'Seat', 50000, 0);

set role anon;

do $$ begin
  perform public.confirm_payment('00000000-0000-0000-0000-000000000000', 'order_TEST000001', 'pay_TEST000001', 'x');
  raise exception 'FAIL anon called confirm_payment';
exception when insufficient_privilege then raise notice 'PASS anon cannot confirm payments';
end $$;

reset role;

set role authenticated;

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$
declare b uuid; tok text;
begin
  b := public.start_booking('5e550000-0000-0000-0000-000000000097', '[{"tier_id":"7e000000-0000-0000-0000-000000000097","qty":2}]', '{}', null, 'v1');
  perform set_config('t.b1', b::text, false);
  -- total = 2 x 500 + 2 x fee 50 = 1100 rupees (Tickkut pays Razorpay's cut)
  tok := public.test_sign('order:' || b || ':order_TEST000001:110000');
  begin perform public.attach_order(b, 'order_TEST000001', 50000, public.test_sign('order:' || b || ':order_TEST000001:50000'));
    raise exception 'FAIL order for the wrong amount attached';
  exception when raise_exception then if sqlerrm <> 'bad_amount' then raise; end if; end;
  begin perform public.attach_order(b, 'order_TEST000001', 110000, 'made-up-token');
    raise exception 'FAIL order with a made-up token attached';
  exception when raise_exception then if sqlerrm <> 'bad_token' then raise; end if; end;
  begin perform public.attach_order(b, 'not an order', 110000, tok);
    raise exception 'FAIL malformed order id attached';
  exception when raise_exception then if sqlerrm <> 'bad_order' then raise; end if; end;
  perform public.attach_order(b, 'order_TEST000001', 110000, tok);
  if public.booking_order(b) <> 'order_TEST000001' then raise exception 'FAIL order not saved on the booking'; end if;
  begin perform public.attach_order(b, 'order_TEST000009', 110000, public.test_sign('order:' || b || ':order_TEST000009:110000'));
    raise exception 'FAIL second order attached';
  exception when raise_exception then if sqlerrm <> 'order_exists' then raise; end if; end;
  raise notice 'PASS orders attach only with the server''s token, for the exact total, once';
end $$;

select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

do $$
declare b uuid := current_setting('t.b1')::uuid;
begin
  if public.booking_order(b) is not null then raise exception 'FAIL another guest sees the order'; end if;
  begin perform public.attach_order(b, 'order_TEST000008', 110000, public.test_sign('order:' || b || ':order_TEST000008:110000'));
    raise exception 'FAIL another guest attached an order';
  exception when raise_exception then if sqlerrm <> 'not_found' then raise; end if; end;
  raise notice 'PASS orders are private to the guest';
end $$;

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$
declare b uuid := current_setting('t.b1')::uuid; r text; x jsonb;
begin
  begin perform public.confirm_payment(b, 'order_TEST000001', 'pay_TEST000001', 'forged');
    raise exception 'FAIL forged signature confirmed a booking';
  exception when raise_exception then if sqlerrm <> 'bad_signature' then raise; end if; end;
  begin perform public.confirm_payment(b, 'order_TEST000777', 'pay_TEST000001', public.test_sign('order_TEST000777|pay_TEST000001'));
    raise exception 'FAIL payment for another order confirmed this booking';
  exception when raise_exception then if sqlerrm <> 'not_found' then raise; end if; end;
  r := public.confirm_payment(b, 'order_TEST000001', 'pay_TEST000001', public.test_sign('order_TEST000001|pay_TEST000001'));
  if r <> 'confirmed' then raise exception 'FAIL payment result %', r; end if;
  x := public.my_bookings(b) -> 0;
  if x ->> 'state' <> 'confirmed' or x ->> 'entry_code' is null then raise exception 'FAIL paid booking not confirmed: %', x; end if;
  if exists (select 1 from public.holds where session_id = '5e550000-0000-0000-0000-000000000097') then raise exception 'FAIL hold left after payment'; end if;
  if public.seats_left('5e550000-0000-0000-0000-000000000097') <> 1 then raise exception 'FAIL seats wrong after payment'; end if;
  if public.confirm_payment(b, 'order_TEST000001', 'pay_TEST000001', public.test_sign('order_TEST000001|pay_TEST000001')) <> 'confirmed' then
    raise exception 'FAIL the same payment told twice gave a different answer';
  end if;
  raise notice 'PASS a real payment confirms the booking once; forged or mismatched ones never do';
end $$;

-- late payments: guest 2222 holds the last seat, lets the hold run out, guest 3333 holds it, then 2222 pays
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

do $$
declare b uuid;
begin
  b := public.start_booking('5e550000-0000-0000-0000-000000000097', '[{"tier_id":"7e000000-0000-0000-0000-000000000097","qty":1}]', '{}', null, 'v1');
  perform set_config('t.b2', b::text, false);
  perform public.attach_order(b, 'order_TEST000002', 55000, public.test_sign('order:' || b || ':order_TEST000002:55000'));
end $$;

reset role;

update public.holds set expires_at = now() - interval '1 minute' where id = (select hold_id from public.bookings where id = current_setting('t.b2')::uuid);

set role authenticated;

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$
declare b uuid;
begin
  b := public.start_booking('5e550000-0000-0000-0000-000000000097', '[{"tier_id":"7e000000-0000-0000-0000-000000000097","qty":1}]', '{}', null, 'v1');
  perform set_config('t.b3', b::text, false);
  perform public.attach_order(b, 'order_TEST000003', 55000, public.test_sign('order:' || b || ':order_TEST000003:55000'));
end $$;

select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

do $$
declare b uuid := current_setting('t.b2')::uuid; r text;
begin
  r := public.confirm_payment(b, 'order_TEST000002', 'pay_TEST000002', public.test_sign('order_TEST000002|pay_TEST000002'));
  if r <> 'refund_due' then raise exception 'FAIL late payment with no free seat gave %', r; end if;
  if public.my_bookings(b) -> 0 ->> 'state' <> 'refund_due' then raise exception 'FAIL refund due not shown to the guest'; end if;
  if public.seats_left('5e550000-0000-0000-0000-000000000097') <> 0 then raise exception 'FAIL late payment took a held seat'; end if;
  raise notice 'PASS a late payment never takes a seat someone else holds; it is marked refund due';
end $$;

-- guest 3333's hold also runs out and the nightly clean-up cancels it, but the seat is free when the payment arrives
reset role;

update public.holds set expires_at = now() - interval '1 minute' where id = (select hold_id from public.bookings where id = current_setting('t.b3')::uuid);

select public.purge_personal_data();

set role authenticated;

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$
declare b uuid := current_setting('t.b3')::uuid; r text;
begin
  if public.my_bookings(b) -> 0 ->> 'state' <> 'cancelled' then raise exception 'FAIL expired checkout not cancelled first'; end if;
  r := public.confirm_payment(b, 'order_TEST000003', 'pay_TEST000003', public.test_sign('order_TEST000003|pay_TEST000003'));
  if r <> 'confirmed' then raise exception 'FAIL late payment with a free seat gave %', r; end if;
  if public.seats_left('5e550000-0000-0000-0000-000000000097') <> 0 then raise exception 'FAIL seats wrong after late payment'; end if;
  raise notice 'PASS a late payment still confirms when the seat is free';
end $$;

reset role;

drop function public.test_sign(text);
