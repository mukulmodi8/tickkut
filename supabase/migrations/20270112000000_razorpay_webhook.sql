-- Razorpay webhook (2026-12-12): Razorpay tells the site about every captured payment, so a guest who pays and never
-- comes back to the site (closed browser, lost signal) still gets the ticket.
-- The site passes Razorpay's message on untouched; the database checks its signature with the webhook secret kept in Vault.
-- One-time setup: Vault -> add secret named razorpay_webhook_secret, the same text as in the Razorpay webhook form.
-- confirm_payment() and the webhook now share settle_payment(), so seats are handled the same way whoever arrives first.

-- Marks a booking paid. Callers must have checked Razorpay's signature. Same rules as confirm_payment() had before.
create or replace function public.settle_payment(p_booking uuid, p_order text, p_payment text) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_b public.bookings%rowtype;
  v_qty int;
begin
  select * into v_b from public.bookings where id = p_booking and razorpay_order_id = p_order;
  if not found then raise exception 'not_found'; end if;
  -- lock the date first (as place_hold does), so a late payment never takes a seat someone else holds
  perform 1 from public.sessions where id = v_b.session_id for update;
  select * into v_b from public.bookings where id = p_booking for update;
  -- the same payment told twice (page reload, or the browser and the webhook): same answer
  if v_b.razorpay_payment_id is not null then
    if v_b.razorpay_payment_id <> p_payment then raise exception 'not_found'; end if;
    return case when v_b.status = 'confirmed' then 'confirmed' else 'refund_due' end;
  end if;
  select sum(qty) into v_qty from public.booking_items where booking_id = p_booking;
  if (v_b.status = 'pending' and exists (select 1 from public.holds h where h.id = v_b.hold_id and h.expires_at > now()))
     or (v_b.status in ('pending', 'cancelled')
         and exists (select 1 from public.sessions s join public.events e on e.id = s.event_id
                     where s.id = v_b.session_id and s.cancelled_at is null and s.starts_at + make_interval(mins => e.late_booking_min) > now())
         and public.seats_left(v_b.session_id) >= v_qty) then
    update public.bookings set status = 'confirmed', razorpay_payment_id = p_payment, paid_at = now(), cancelled_at = null, hold_id = null
    where id = p_booking;
    delete from public.holds where id = v_b.hold_id;
    return 'confirmed';
  end if;
  update public.bookings set status = 'cancelled', razorpay_payment_id = p_payment, paid_at = now(),
    cancelled_at = coalesce(cancelled_at, now()), hold_id = null
  where id = p_booking;
  delete from public.holds where id = v_b.hold_id;
  return 'refund_due';
end;
$$;

-- The guest's browser says the order was paid: checks Razorpay's signature, then settles.
create or replace function public.confirm_payment(p_booking uuid, p_order text, p_payment text, p_signature text) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_secret text := public.razorpay_secret();
begin
  if v_secret is null then raise exception 'payments_off'; end if;
  if coalesce(p_payment, '') !~ '^pay_[A-Za-z0-9]{6,40}$' then raise exception 'bad_signature'; end if;
  if p_signature is distinct from public.hmac_hex(p_order || '|' || p_payment, v_secret) then raise exception 'bad_signature'; end if;
  return public.settle_payment(p_booking, p_order, p_payment);
end;
$$;

-- Razorpay's own message, word for word, with the signature from its X-Razorpay-Signature header.
-- Returns 'confirmed', 'refund_due', or 'ignored' (another kind of message, or a payment that is not a Tickkut booking).
create or replace function public.razorpay_webhook(p_body text, p_signature text) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_secret text;
  v_pay jsonb;
  v_booking uuid;
begin
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'razorpay_webhook_secret' order by created_at desc limit 1;
  if coalesce(v_secret, '') = '' then raise exception 'webhook_off'; end if;
  if p_body is null or length(p_body) > 100000 or p_signature is distinct from public.hmac_hex(p_body, v_secret) then
    raise exception 'bad_signature';
  end if;
  if p_body::jsonb ->> 'event' is distinct from 'payment.captured' then return 'ignored'; end if;
  v_pay := p_body::jsonb #> '{payload,payment,entity}';
  select id into v_booking from public.bookings where razorpay_order_id = v_pay ->> 'order_id';
  if v_booking is null or coalesce(v_pay ->> 'id', '') !~ '^pay_[A-Za-z0-9]{6,40}$' then return 'ignored'; end if;
  return public.settle_payment(v_booking, v_pay ->> 'order_id', v_pay ->> 'id');
end;
$$;

revoke execute on function public.settle_payment(uuid, text, text), public.razorpay_webhook(text, text) from public, anon, authenticated;

-- Razorpay is not signed in to Tickkut; the signature is what proves the message is real.
grant execute on function public.razorpay_webhook(text, text) to anon;
