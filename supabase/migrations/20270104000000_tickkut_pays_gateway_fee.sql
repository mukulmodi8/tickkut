-- Tickkut pays Razorpay's cut itself (decided 2026-12-10). Until now ticket_fee_paise() grossed the guest's convenience fee up
-- by gateway_fee_percent (2.36%), so a Rs 799 ticket showed a Rs 101.25 fee. Card rules frown on passing the gateway's
-- charge to the buyer, so the guest now pays only our fee (Rs 80 on Rs 799) and Razorpay's cut comes out of it.
-- Nothing else changes: the host still gets 100% of the price. Setting gateway_fee_percent above 0 in the admin settings
-- brings the old add-on back. Bookings already made keep the fee they were made with.

alter table public.app_settings alter column gateway_fee_percent set default 0;

update public.app_settings set gateway_fee_percent = 0 where id;
