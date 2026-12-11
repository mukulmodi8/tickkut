# Payment gateway + host payouts plan (saved 2026-12-10)

To build when the live payment gateway is connected. Nothing here is built yet.

## Gateway
- Choose **Cashfree** or **Razorpay**. Cashfree: 1.95% + GST standard (UPI included), 0% platform fee on the first Rs 20 lakh for
  new merchants (GST, Rs 199 KYC fee and some cards still charged). Get the rate for the account confirmed in writing.
- UPI is not free from gateways on standard plans (about 2%); only the bank MDR is 0%.
- Host payouts must split automatically (RBI payment aggregator rules): **Cashfree Easy Split** or **Razorpay Route**.
  Ask the account manager to switch it on during KYC.
- Switching to Cashfree means: new order code (lib/razorpay.ts), Cashfree checkout in PayButton, payment confirmed by asking
  Cashfree for the order status + a webhook (instead of the Razorpay signature check in Postgres), "Razorpay" -> "Cashfree" in
  policies, privacy and admin labels, full retest with sandbox keys. Keep Razorpay open until Cashfree live mode is approved.

## Fee (decided)
- One flat convenience fee for every guest, whatever the payment method (no surcharge for cards: RBI rule).
- Fee: 10% of the ticket price, at least Rs 12 (Rs 10 on very cheap tickets), at most Rs 99 up to Rs 1,000, then Rs 99 + 3% of
  the part above Rs 1,000. Shown on the event page and at checkout.
- Tickkut pays the gateway's charge out of the fee (gateway_fee_percent = 0).

## Host launch bonus (2% on top of the payout)
Example, one Rs 799 ticket:

| | Amount |
|---|---|
| Guest pays (799 + fee 80) | Rs 879 |
| Gateway (about 2.36%) | - Rs 20.74 |
| Host: ticket price + 2% bonus (15.98) | Rs 814.98 |
| Tickkut keeps | Rs 43.28 |

Rules (agreed 2026-12-10):
- Paid tickets only; first 3 months or each host's first 3 events; at most Rs 2,000 bonus per host in total.
- No bonus on refunded tickets; the bonus is saved on each booking when it is made.
- Shown as its own line on the payout statement and host dashboard ("Rs 799 tickets + Rs 15.98 launch bonus").
- Host agreement gets a short "Launch bonus" paragraph (amount, when paid, end date, refunds excluded).
- Tax: bonus is host income and a Tickkut marketing cost: ask the CA (with the GST / TCS questions).
- Paid through the automatic split (Easy Split / Route), so build it together with payouts.
