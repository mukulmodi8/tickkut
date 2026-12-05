-- Phase 4 (2026-12-08): online payments with Razorpay (test mode first).
-- How a paid booking gets confirmed, without ever giving the website a master key to the database:
--   1. The site's server creates a Razorpay order for the booking's total and calls attach_order() with a token
--      (an HMAC made with the Razorpay key secret). Only the server knows the secret, so a guest cannot attach a
--      cheaper order to an expensive booking.
--   2. The guest pays in Razorpay's window. Razorpay returns a signature (HMAC of order id | payment id).
--   3. confirm_payment() checks that signature here in the database, with the same secret kept in Supabase Vault.
--      A fake or copied payment never confirms a booking.
-- A payment that arrives after the hold ran out still confirms if the seats are free; otherwise the booking is marked
-- "refund due" (paid, not booked) so the owner refunds it. Automatic refunds and the Razorpay webhook come next.
-- One-time setup in Supabase: Vault -> add secret named razorpay_key_secret (see SUPABASE-SETUP.md).
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

create extension if not exists pgcrypto with schema extensions;

-- The Razorpay key secret from Supabase Vault. Only the payment functions below may read it.
create function public.razorpay_secret() returns text
language sql stable security definer set search_path = public as $$
  select decrypted_secret from vault.decrypted_secrets where name = 'razorpay_key_secret' order by created_at desc limit 1;
$$;

create function public.hmac_hex(p_data text, p_key text) returns text
language sql immutable set search_path = public as $$
  select encode(extensions.hmac(convert_to(p_data, 'UTF8'), convert_to(p_key, 'UTF8'), 'sha256'), 'hex');
$$;

-- The Razorpay order already made for one of your bookings (so trying again reuses it). Null when there is none.
create function public.booking_order(p_booking uuid) returns text
language sql stable security definer set search_path = public as $$
  select razorpay_order_id from public.bookings where id = p_booking and user_id = auth.uid() and status = 'pending';
$$;

-- Links a Razorpay order to your unpaid booking. p_token proves the site's server made the order for this amount.
create function public.attach_order(p_booking uuid, p_order text, p_amount int, p_token text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_b public.bookings%rowtype;
  v_secret text := public.razorpay_secret();
begin
  if v_secret is null then raise exception 'payments_off'; end if;
  if coalesce(p_order, '') !~ '^order_[A-Za-z0-9]{6,40}$' then raise exception 'bad_order'; end if;
  select * into v_b from public.bookings where id = p_booking and user_id = auth.uid() for update;
  if not found then raise exception 'not_found'; end if;
  if v_b.status <> 'pending' or not exists (select 1 from public.holds h where h.id = v_b.hold_id and h.expires_at > now()) then
    raise exception 'not_payable';
  end if;
  if p_amount is distinct from v_b.total_paise then raise exception 'bad_amount'; end if;
  if p_token is distinct from public.hmac_hex('order:' || p_booking || ':' || p_order || ':' || p_amount, v_secret) then raise exception 'bad_token'; end if;
  if v_b.razorpay_order_id is not null then raise exception 'order_exists'; end if;
  update public.bookings set razorpay_order_id = p_order where id = p_booking;
end;
$$;

-- Razorpay says the order was paid. Returns 'confirmed', or 'refund_due' when the seats were no longer free.
create function public.confirm_payment(p_booking uuid, p_order text, p_payment text, p_signature text) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_b public.bookings%rowtype;
  v_secret text := public.razorpay_secret();
  v_qty int;
begin
  if v_secret is null then raise exception 'payments_off'; end if;
  if coalesce(p_payment, '') !~ '^pay_[A-Za-z0-9]{6,40}$' then raise exception 'bad_signature'; end if;
  if p_signature is distinct from public.hmac_hex(p_order || '|' || p_payment, v_secret) then raise exception 'bad_signature'; end if;
  select * into v_b from public.bookings where id = p_booking and razorpay_order_id = p_order;
  if not found then raise exception 'not_found'; end if;
  -- lock the date first (as place_hold does), so a late payment never takes a seat someone else holds
  perform 1 from public.sessions where id = v_b.session_id for update;
  select * into v_b from public.bookings where id = p_booking for update;
  -- the same payment told twice (page reload): same answer
  if v_b.razorpay_payment_id is not null then
    if v_b.razorpay_payment_id <> p_payment then raise exception 'not_found'; end if;
    return case when v_b.status = 'confirmed' then 'confirmed' else 'refund_due' end;
  end if;
  select sum(qty) into v_qty from public.booking_items where booking_id = p_booking;
  if (v_b.status = 'pending' and exists (select 1 from public.holds h where h.id = v_b.hold_id and h.expires_at > now()))
     or (v_b.status in ('pending', 'cancelled')
         and exists (select 1 from public.sessions s where s.id = v_b.session_id and s.cancelled_at is null and s.starts_at > now())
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

-- my_bookings() as before, plus the state refund_due: paid, but the seats were gone (or the date was called off).
create or replace function public.my_bookings(p_booking uuid default null) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by x ->> 'starts_at' desc), '[]'::jsonb) from (
    select jsonb_build_object(
      'id', b.id, 'entry_code', case when b.status = 'confirmed' then b.entry_code end,
      'state', case when b.status = 'pending' and h.expires_at > now() then 'awaiting_payment'
                    when b.status = 'pending' then 'expired'
                    when b.status = 'cancelled' and b.paid_at is not null then 'refund_due'
                    else b.status::text end,
      'hold_expires_at', case when b.status = 'pending' then h.expires_at end,
      'ticket_paise', b.ticket_paise, 'fee_paise', b.fee_paise, 'total_paise', b.total_paise,
      'answers', b.answers, 'created_at', b.created_at,
      'event', jsonb_build_object('id', e.id, 'title', e.title, 'slug', e.slug, 'code', e.code, 'privacy', e.privacy,
        'kind', e.kind, 'colors', to_jsonb(e.colors), 'area', e.area, 'city', e.city, 'host_name', hs.public_name,
        'venue', case when e.venue_is_private and b.status <> 'confirmed' then e.area else e.venue_name end,
        'address', case when b.status = 'confirmed' then sec.full_address end,
        'questions', e.guest_questions),
      'starts_at', s.starts_at, 'duration_min', e.duration_min, 'session_cancelled', s.cancelled_at is not null,
      'items', (select jsonb_agg(jsonb_build_object('name', t.name, 'qty', bi.qty, 'unit_paise', bi.unit_paise) order by t.sort)
                from public.booking_items bi join public.tiers t on t.id = bi.tier_id where bi.booking_id = b.id)
    ) as x
    from public.bookings b
    join public.events e on e.id = b.event_id
    join public.hosts hs on hs.id = e.host_id
    join public.sessions s on s.id = b.session_id
    left join public.holds h on h.id = b.hold_id
    left join public.event_secrets sec on sec.event_id = e.id
    where b.user_id = auth.uid() and (p_booking is null or b.id = p_booking)
  ) q;
$$;

revoke execute on function public.razorpay_secret(), public.hmac_hex(text, text), public.booking_order(uuid),
  public.attach_order(uuid, text, int, text), public.confirm_payment(uuid, text, text, text) from public, anon, authenticated;

grant execute on function public.booking_order(uuid), public.attach_order(uuid, text, int, text),
  public.confirm_payment(uuid, text, text, text) to authenticated;
