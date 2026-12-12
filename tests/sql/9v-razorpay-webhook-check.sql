-- Razorpay webhook (20270112000000_razorpay_webhook.sql): a paid booking is confirmed even when the guest never comes back.
reset role;

-- test-only helpers: sign like Razorpay, and build its payment.captured message
create function public.t9v_sign(p text) returns text language sql security definer set search_path = public as $$
  select public.hmac_hex(p, 'webhook_secret_for_local_checks');
$$;

create function public.t9v_pay_sign(p text) returns text language sql security definer set search_path = public as $$
  select public.hmac_hex(p, public.razorpay_secret());
$$;

create function public.t9v_body(p_event text, p_order text, p_payment text) returns text language sql as $$
  select jsonb_build_object('event', p_event, 'payload', jsonb_build_object('payment', jsonb_build_object('entity',
    jsonb_build_object('id', p_payment, 'order_id', p_order, 'status', 'captured', 'description', 'कला वर्कशॉप'))))::text;
$$;

create function public.t9v_order(b uuid, o text, amount int) returns void language sql security definer set search_path = public as $$
  select public.attach_order(b, o, amount, public.hmac_hex('order:' || b || ':' || o || ':' || amount, public.razorpay_secret()));
$$;

insert into public.events (id, code, slug, host_id, title, kind, category, city, area, status, privacy, max_per_booking) values
  ('eeeeeeee-0000-0000-0000-00000000009c', 'hook9vcode', 'hook-test', 'aaaaaaaa-0000-0000-0000-000000000001', 'Hook Test 9v', 'workshop', 'Art & Craft', 'Jabalpur', 'Napier Town', 'published', 'public', 4);

insert into public.sessions (id, event_id, starts_at, capacity) values
  ('5e550000-0000-0000-0000-00000000009c', 'eeeeeeee-0000-0000-0000-00000000009c', now() + interval '7 days', 2);

insert into public.tiers (id, event_id, name, price_paise, sort) values
  ('7e000000-0000-0000-0000-00000000009c', 'eeeeeeee-0000-0000-0000-00000000009c', 'Seat', 50000, 0);

set role authenticated;

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$
declare b uuid;
begin
  b := public.start_booking('5e550000-0000-0000-0000-00000000009c', '[{"tier_id":"7e000000-0000-0000-0000-00000000009c","qty":1}]', '{}', null, 'v1');
  perform set_config('t9v.b1', b::text, false);
  perform public.t9v_order(b, 'order_HOOK000001', 55000);
  begin perform public.settle_payment(b, 'order_HOOK000001', 'pay_HOOK000001');
    raise exception 'FAIL a guest marked their own booking paid';
  exception when insufficient_privilege then raise notice 'PASS guests cannot mark a booking paid themselves'; end;
end $$;

set role anon;

select set_config('request.jwt.claim.sub', '', false);

do $$
declare body text := public.t9v_body('payment.captured', 'order_HOOK000001', 'pay_HOOK000001');
begin
  begin perform public.razorpay_webhook(body, public.t9v_sign(body)); raise exception 'FAIL worked without a webhook secret';
  exception when raise_exception then if sqlerrm <> 'webhook_off' then raise; end if; end;
  begin perform public.settle_payment(current_setting('t9v.b1')::uuid, 'order_HOOK000001', 'pay_HOOK000001'); raise exception 'FAIL anon settled a payment';
  exception when insufficient_privilege then null; end;
  raise notice 'PASS the webhook stays off until its secret is in Vault';
end $$;

reset role;

insert into vault.decrypted_secrets (name, decrypted_secret) values ('razorpay_webhook_secret', 'webhook_secret_for_local_checks');

set role anon;

do $$
declare body text := public.t9v_body('payment.captured', 'order_HOOK000001', 'pay_HOOK000001'); other text;
begin
  begin perform public.razorpay_webhook(body, 'forged'); raise exception 'FAIL forged message accepted';
  exception when raise_exception then if sqlerrm <> 'bad_signature' then raise; end if; end;
  begin perform public.razorpay_webhook(body, null); raise exception 'FAIL unsigned message accepted';
  exception when raise_exception then if sqlerrm <> 'bad_signature' then raise; end if; end;
  begin perform public.razorpay_webhook(body || ' ', public.t9v_sign(body)); raise exception 'FAIL changed message accepted';
  exception when raise_exception then if sqlerrm <> 'bad_signature' then raise; end if; end;
  raise notice 'PASS forged, unsigned or changed messages are refused';
  other := public.t9v_body('payment.failed', 'order_HOOK000001', 'pay_HOOK000001');
  if public.razorpay_webhook(other, public.t9v_sign(other)) <> 'ignored' then raise exception 'FAIL a failed payment was not ignored'; end if;
  other := public.t9v_body('payment.captured', 'order_NOTOURS01', 'pay_HOOK000009');
  if public.razorpay_webhook(other, public.t9v_sign(other)) <> 'ignored' then raise exception 'FAIL a payment for something else was not ignored'; end if;
  other := public.t9v_body('payment.captured', null, 'pay_HOOK000009');
  if public.razorpay_webhook(other, public.t9v_sign(other)) <> 'ignored' then raise exception 'FAIL a payment without an order was not ignored'; end if;
  raise notice 'PASS failed payments and payments for other things change nothing';
  if public.razorpay_webhook(body, public.t9v_sign(body)) <> 'confirmed' then raise exception 'FAIL real payment not confirmed'; end if;
  if public.razorpay_webhook(body, public.t9v_sign(body)) <> 'confirmed' then raise exception 'FAIL the same message twice gave another answer'; end if;
end $$;

reset role;

do $$ begin
  if (select status::text from public.bookings where id = current_setting('t9v.b1')::uuid) <> 'confirmed' then raise exception 'FAIL booking not confirmed'; end if;
  if public.seats_left('5e550000-0000-0000-0000-00000000009c') <> 1 then raise exception 'FAIL seats wrong after the webhook'; end if;
  if (select count(*) from public.email_outbox where subject = 'Your ticket: Hook Test 9v') <> 1 then raise exception 'FAIL not exactly one ticket email'; end if;
  raise notice 'PASS the webhook confirms the booking once and sends one ticket email';
end $$;

-- the guest does come back after all: the browser's confirmation gives the same answer
set role authenticated;

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$ begin
  if public.confirm_payment(current_setting('t9v.b1')::uuid, 'order_HOOK000001', 'pay_HOOK000001',
    public.t9v_pay_sign('order_HOOK000001|pay_HOOK000001')) <> 'confirmed' then
    raise exception 'FAIL browser after webhook gave another answer';
  end if;
  raise notice 'PASS browser and webhook can both report the same payment';
end $$;

-- a late payment through the webhook: the hold ran out and someone else has the last seat
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

do $$
declare b uuid;
begin
  b := public.start_booking('5e550000-0000-0000-0000-00000000009c', '[{"tier_id":"7e000000-0000-0000-0000-00000000009c","qty":1}]', '{}', null, 'v1');
  perform set_config('t9v.b2', b::text, false);
  perform public.t9v_order(b, 'order_HOOK000002', 55000);
end $$;

reset role;

update public.holds set expires_at = now() - interval '1 minute' where id = (select hold_id from public.bookings where id = current_setting('t9v.b2')::uuid);

set role authenticated;

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

select public.start_booking('5e550000-0000-0000-0000-00000000009c', '[{"tier_id":"7e000000-0000-0000-0000-00000000009c","qty":1}]', '{}', null, 'v1');

set role anon;

do $$
declare body text := public.t9v_body('payment.captured', 'order_HOOK000002', 'pay_HOOK000002'); r text;
begin
  r := public.razorpay_webhook(body, public.t9v_sign(body));
  if r <> 'refund_due' then raise exception 'FAIL late webhook payment gave %', r; end if;
  raise notice 'PASS a late payment through the webhook is marked refund due, never overbooked';
end $$;

reset role;

drop function public.t9v_sign(text);

drop function public.t9v_pay_sign(text);

drop function public.t9v_body(text, text, text);

drop function public.t9v_order(uuid, text, int);
