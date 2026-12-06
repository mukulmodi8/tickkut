-- Checks for the fee rules (20261215000000_fee_rules.sql). Runs after 9d-question-types-check.sql.

do $$
declare r record;
begin
  -- (ticket in paise, expected convenience fee in paise): 10%, floor ₹12, ₹10 on very cheap tickets, max ₹99, whole rupees
  for r in select * from (values (0, 0), (4900, 1000), (6600, 1000), (7900, 1200), (9900, 1200), (11900, 1200), (12000, 1200), (14000, 1400),
      (14900, 1500), (19900, 2000), (29900, 3000), (35000, 3500), (48000, 4800), (49900, 5000), (84900, 8500), (98900, 9900),
      (99000, 9900), (100000, 9900), (150000, 9900), (300000, 9900)) as v(price, expected) loop
    if public.fee_for_price(r.price) <> r.expected then
      raise exception 'FAIL fee for % paise is %, expected %', r.price, public.fee_for_price(r.price), r.expected;
    end if;
  end loop;
  raise notice 'PASS convenience fee: 10%%, at least Rs 12, Rs 10 on very cheap tickets, at most Rs 99, whole rupees';
end $$;

do $$
declare r record; kept numeric;
begin
  -- worked examples from the plan: Rs 350 -> fee 35 + Razorpay 9.31, Rs 500 -> 50 + 13.30, Rs 199 -> 20 + 5.30, Rs 99 -> 12 + 2.69
  if public.ticket_fee_paise(35000) <> 4431 or public.ticket_fee_paise(50000) <> 6330 or public.ticket_fee_paise(19900) <> 2530 or public.ticket_fee_paise(9900) <> 1469 then
    raise exception 'FAIL worked examples: %, %, %', public.ticket_fee_paise(35000), public.ticket_fee_paise(50000), public.ticket_fee_paise(19900);
  end if;
  if public.ticket_fee_paise(0) <> 0 then raise exception 'FAIL free ticket pays a fee'; end if;
  -- Razorpay keeps 2.36% of everything the guest pays; what is left must be the ticket plus our fee, never short and never more than 1 paise over
  for r in select p from unnest(array[1000, 4900, 9900, 11900, 19900, 35000, 50000, 84900, 100000, 250000, 999900]) p loop
    kept := (r.p + public.ticket_fee_paise(r.p)) * (100 - 2.36) / 100;
    if kept < r.p + public.fee_for_price(r.p) or kept - (r.p + public.fee_for_price(r.p)) >= 1 then
      raise exception 'FAIL Razorpay add-on for % paise leaves % of %', r.p, kept, r.p + public.fee_for_price(r.p);
    end if;
  end loop;
  raise notice 'PASS the guest also pays Razorpay''s cut, so the host gets the full price and we get the full fee';
end $$;

do $$
begin
  if (select host_commission_percent from public.app_settings) <> 0 then raise exception 'FAIL host commission should start at 0'; end if;
  raise notice 'PASS host commission is 0 for now';
end $$;
