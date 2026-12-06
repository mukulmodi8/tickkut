// Tickkut business rules, carried over from the first site (projects/bookkiya server.js + app.js).
// Each one becomes a real test when its phase is built. Run with: npm test
// [SQL] = already checked against the database by tests/sql/check-schema.sh
import { describe, test } from "node:test";

describe("seats and holds (phase 3)", () => {
  test.todo("[SQL] two people can never take the last seat: holds lock the session row (no overselling)");
  test.todo("[SQL] one live hold per person per session; holding again replaces the old hold");
  test.todo("[SQL] a booking cannot hold more than the event's max tickets per booking");
  test.todo("an unpaid hold expires after 15 minutes and its seats go back on sale");
  test.todo("a payment that arrives after the hold expired and the seats were taken is refunded in full");
  test.todo("a sold-out session cannot be picked; seats left = capacity - confirmed tickets - live holds");
  test.todo("live seat counts update on open pages without a reload (Supabase Realtime)");
});

describe("prices, fees and payouts (phase 4)", () => {
  test.todo("guests pay a convenience fee per PAID ticket (10% of the price, ₹12 to ₹99, plus Razorpay's cut); free tickets have no fee");
  test.todo("host share = 100% of the ticket price; the convenience fee and the gateway fee are paid by the guest");
  test.todo("no host commission for now (host_commission_percent = 0)");
  test.todo("payouts go out about 2 days after the event");
  test.todo("an open report on an event holds that event's payout");
  test.todo("a refund due after payout is recovered from the host (7 days) or from future payouts");
  test.todo("Razorpay webhook signature is checked before a booking is marked paid; the same payment id is never used twice");
});

describe("cancellations and refunds (phase 4)", () => {
  test.todo("paid tickets are final: guests cannot cancel or get a refund");
  test.todo("free bookings can be cancelled any time before the event, freeing the seats");
  test.todo("host cancels or the event does not happen: full refund including the convenience fee");
  test.todo("host changes date, time or place: a guest who says it does not suit them gets a full refund");
  test.todo("unfinished payments are released with nothing charged");
  test.todo("each booking stores the terms version the guest agreed to");
});

describe("new hosts and host accounts (phase 5)", () => {
  test.todo("[SQL] a host must have a verified phone number");
  test.todo("[SQL] an unverified host can have at most 2 upcoming published events");
  test.todo("[SQL] hosts cannot verify (approve) themselves");
  test.todo("an unverified host can sell at most ₹10,000 in paid tickets; at the limit, or when not even the cheapest paid ticket fits, paid bookings pause");
  test.todo("a paused host's events take no new bookings");
  test.todo("hosts are asked to agree again when the host terms version changes, before their next publish");
  test.todo("an event always shows the host account's public name");
});

describe("ratings and reports (phase 6)", () => {
  test.todo("only a guest with a confirmed (and paid, if paid) booking can rate, after the event ends, within 14 days");
  test.todo("one rating per booking; stars 1-5; tags only from the fixed list (max 5); review up to 500 characters");
  test.todo("a host's score shows only once they have 3 visible ratings; hidden ratings never count");
  test.todo("hosts can reply once to each rating, in public");
  test.todo("the same person cannot report the same event twice within 24 hours; at most 200 reports an hour site-wide");
  test.todo("the host is never told who reported");
  test.todo("private (link-only / approval) events count towards the host's public rating");
});

describe("door check-in (phase 5)", () => {
  test.todo("a ticket's QR code or 6-character entry code admits the booked number of people, once");
  test.todo("a ticket for a different session or event is refused");
  test.todo("the door screen shows only the last 4 digits of the guest's phone");
});

describe("privacy and the interest list (phase 2 / 6)", () => {
  test.todo("[SQL] the consent tick is stored with the exact text and version; it is never pre-ticked in the UI");
  test.todo("[SQL] hosts see only the interest COUNT, never names or contacts");
  test.todo("interest without consent is deleted 30 days after the date is announced");
  test.todo("interest with consent stays until the person taps Stop messages");
  test.todo("owner can download the interest list per event or all, with a consent column");
  test.todo("guest names and contacts are cleared 90 days after the event; hosts can open the guest list for 14 days");
  test.todo("guests who signed in with Google and have no phone appear on attendee lists with name + email");
});

describe("host questions for guests (optional; phase 3 / 5)", () => {
  test.todo("questions are OFF by default: an event with no questions books exactly as before, no extra step");
  test.todo("a host can switch on 'Ask guests a few questions' and add up to 5: yes/no, short answer, number, pick one");
  test.todo("[SQL] more than 5 questions, an unknown kind, or a 'pick one' with fewer than 2 choices is refused");
  test.todo("[SQL] questions asking for ID numbers, bank/UPI details, passwords, OTPs, religion, caste or health are refused");
  test.todo("required questions must be answered before payment; optional ones may be left empty");
  test.todo("the guest sees which host gets the answers; only that event's host can read them (in the guest list and download)");
  test.todo("[SQL] answers are wiped with the other personal data, 90 days after the event");
  test.todo("approval events reuse the same questions on the join request");
});

describe("invite-only events (phase 5)", () => {
  test.todo("[SQL] link-only events never appear on home, search, category or the host page; only via /e/<code>");
  test.todo("[SQL] the invite code is checked ignoring case and spaces; a wrong code is refused");
  test.todo("[SQL] the full address of a home / private venue is shown only to confirmed guests");
  test.todo("approval events: guests request with the host's questions; host approves or declines");
  test.todo("approved guests of paid approval events must pay within 24 hours, or the spot is released");
  test.todo("guests the host invites directly (phone or email) skip the request step");
  test.todo("private events pay the same fee and follow the same new-host limits and reports");
});

describe("sign-in (phase 2)", () => {
  test.todo("guests can continue with Google, phone + SMS code, or an email code");
  test.todo("a person can link a phone and a Google account to one account");
  test.todo("a profile row is created for every new sign-up");
});
