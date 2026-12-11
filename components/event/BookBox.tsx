"use client";
import Link from "next/link";
import { startTransition, useActionState, useState } from "react";
import { startBooking } from "@/lib/actions/booking";
import { inr, relDay, time } from "@/lib/format";
import { feePaise } from "@/lib/site";
import type { EventAccess, EventDetail } from "@/lib/types";
import GuestQuestions from "./GuestQuestions";

function spotInfo(left: number, cap: number): [string, string] {
  if (left <= 0) return ["bad", "Sold out"];
  if (left <= 5) return ["bad", `Only ${left} left`];
  return [left / cap < 0.4 ? "warn" : "ok", `${left} spots left`];
}

/** A date that has begun but still takes bookings (the host keeps booking open for latecomers at the door). */
const started = (s: EventDetail["sessions"][number]) => Boolean(s.salesEnd) && new Date(s.startsAt).getTime() <= Date.now();

/** Session picker, ticket counts and total. With Supabase connected the button starts a real booking:
 *  free tickets are confirmed at once, paid ones go to checkout with the seats held. */
/** access: what a link-only event asks for ("code", "guest_list" or "open"); unknown in sample mode, so the code box shows.
 *  paidOpen: false until the Razorpay keys are set on the server; paid tickets then show "Opens soon" and free ones still book. */
export default function BookBox({ event: ev, live, paidOpen, signedIn, path, access, phone }: { event: EventDetail; live: boolean; paidOpen: boolean; signedIn: boolean; path: string; access?: EventAccess; phone?: { verified: string | null; saved: string | null } }) {
  const [state, action, pending] = useActionState(startBooking, {});
  const firstOpen = Math.max(0, ev.sessions.findIndex((s) => s.left > 0));
  const [si, setSi] = useState(firstOpen);
  const [qty, setQty] = useState<Record<string, number>>({});
  const s = ev.sessions[si];
  const venue = ev.venueIsPrivate ? ev.area : `${ev.venueName}, ${ev.area}`;

  if (!s) {
    return (
      <aside className="book" id="book">
        <h2>Book your spot</h2>
        <div className="notice">There are no upcoming dates for this {ev.kind} right now. Check back soon, or see what else is on.</div>
        <Link className="btn block" style={{ marginTop: 14 }} href="/">See other events</Link>
      </aside>
    );
  }

  const n = Object.values(qty).reduce((a, b) => a + b, 0);
  const cap = Math.min(ev.maxPerBooking, s.left);
  const tickets = ev.tiers.reduce((sum, t) => sum + (qty[t.id] ?? 0) * t.pricePaise, 0);
  // The fee amount is shown here, not only at checkout, so the price is not "drip pricing" (2023 dark patterns guidelines).
  const fees = ev.tiers.reduce((sum, t) => sum + (qty[t.id] ?? 0) * feePaise(t.pricePaise), 0);
  const add = (id: string, d: number) => setQty((q) => ({ ...q, [id]: Math.max(0, (q[id] ?? 0) + d) }));

  return (
    // onSubmit sends the form ourselves, so React does not clear the code and answers when the booking comes back with an error
    <form className="book" id="book" aria-labelledby="book-h" action={action}
      onSubmit={(e) => { e.preventDefault(); const data = new FormData(e.currentTarget); startTransition(() => action(data)); }}>
      <input type="hidden" name="session" value={s.id} />
      <input type="hidden" name="items" value={JSON.stringify(ev.tiers.filter((t) => qty[t.id]).map((t) => ({ tier_id: t.id, qty: qty[t.id] })))} />
      <input type="hidden" name="back" value={path} />
      <h2 id="book-h">Book your spot</h2>
      <p className="sub">Pick a date, then your tickets.{live && <> <span className="livepill"><i />Live</span></>}</p>
      <div className="sess" role="group" aria-label="Dates">
        {ev.sessions.map((x, i) => {
          const [c, label] = spotInfo(x.left, x.capacity);
          return (
            <button key={x.id} type="button" disabled={x.left <= 0} aria-pressed={i === si} onClick={() => { setSi(i); setQty({}); }}>
              <span><b>{relDay(x.startsAt)} · {time(x.startsAt)}</b><small>{started(x) ? `Started · book till ${time(x.salesEnd!)}` : venue}</small></span>
              <span className={`spot ${c}`}>{label}</span>
            </button>
          );
        })}
      </div>
      <div className="bar" title={`${s.capacity - s.left} of ${s.capacity} booked`}><i style={{ width: `${Math.round(((s.capacity - s.left) / s.capacity) * 100)}%` }} /></div>
      {ev.privacy === "link_only" && access === "guest_list" && (
        <p className="notice invite" role="note"><b>Invite only.</b> Book with the phone number or email the host invited.</p>
      )}
      {ev.privacy === "link_only" && (access === undefined || access === "code") && (
        <label className="invite">
          <span>Invite code <small className="muted">(if the host gave you one)</small></span>
          <input name="invite" autoComplete="off" maxLength={20} placeholder="e.g. ROOF24" />
        </label>
      )}
      {ev.tiers.map((t) => {
        const q = qty[t.id] ?? 0;
        return (
          <div className="tier" key={t.id}>
            <div className="t"><b>{t.name}</b>{t.note && <small>{t.note}</small>}</div>
            <span className="pr">{inr(t.pricePaise)}{t.pricePaise > 0 && <small>+ {inr(feePaise(t.pricePaise))} fee</small>}</span>
            {t.pricePaise > 0 && !paidOpen ? <small className="muted">Opens soon</small> : <div className="qty">
              <button type="button" aria-label={`Remove one ${t.name}`} disabled={q === 0} onClick={() => add(t.id, -1)}>−</button>
              <span aria-live="polite">{q}</span>
              <button type="button" aria-label={`Add one ${t.name}`} disabled={n >= cap} onClick={() => add(t.id, 1)}>+</button>
            </div>}
          </div>
        );
      })}
      {n > 0 && <GuestQuestions questions={ev.guestQuestions} host={ev.host.name}
        ask={live && signedIn} phone={{ verified: phone?.verified ?? null, saved: phone?.saved ?? null }} />}
      <div className="book-total">
        <span>{n ? `${n} ${n === 1 ? "ticket" : "tickets"}` : "No tickets selected"}</span>
        <b>{n ? (tickets === 0 ? "Free" : inr(tickets)) : "—"}</b>
      </div>
      {tickets > 0 && <p className="sub book-fee">Plus {inr(fees)} convenience fee: {inr(tickets + fees)} in all.</p>}
      {state.error && <p className="book-error" role="alert">{state.error}</p>}
      {!live ? (
        <button type="button" className="btn block" disabled>{n ? "Booking opens soon" : "Select tickets"}</button>
      ) : !signedIn ? (
        <Link className="btn block" href={`/signin?next=${encodeURIComponent(path)}`}>Sign in to book</Link>
      ) : (
        <button type="submit" className="btn block" disabled={!n || pending || s.left <= 0}>
          {!n ? "Select tickets" : pending ? "Holding your spots…" : tickets === 0 ? "Book for free" : "Continue to checkout"}
        </button>
      )}
      <p className="sub book-fine">
        {s.left <= 0 ? "This session is sold out." : `${paidOpen ? "Pay securely online by UPI, card or netbanking when you book. " : ""}${ev.maxPerBooking === 1 ? "One ticket per person." : `Up to ${ev.maxPerBooking} tickets per booking.`}`}
        {!live && n > 0 && " Online booking switches on soon."}
        {live && !paidOpen && ev.tiers.some((t) => t.pricePaise > 0) && " Paid tickets open for booking soon."}
      </p>
      {live && signedIn && n > 0 && tickets === 0 && <p className="sub book-fine">By booking you agree to the <Link href="/policies/terms">attendee terms</Link> and the <Link href="/policies/refunds">cancellation policy</Link>, and you have read the <Link href="/policies/privacy">privacy policy</Link>.</p>}
      <Link className="report-link" href="/policies/contact">
        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" aria-hidden="true"><path d="M5 21V4h11l-1.5 4L16 12H5" /></svg>Report this event
      </Link>
    </form>
  );
}
