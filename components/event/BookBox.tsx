"use client";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { startTransition, useActionState, useEffect, useState } from "react";
import { startBooking } from "@/lib/actions/booking";
import { inr, relDay, time } from "@/lib/format";
import { feePaise } from "@/lib/site";
import type { EventAccess, EventDetail, Phase, Tier } from "@/lib/types";
import GuestQuestions from "./GuestQuestions";

function spotInfo(left: number, cap: number): [string, string] {
  if (left <= 0) return ["bad", "Sold out"];
  if (left <= 5) return ["bad", `Only ${left} left`];
  return [left / cap < 0.4 ? "warn" : "ok", `${left} spots left`];
}

/** Spots still for sale on a date. In phase mode tickets dropped from an ended phase do not count. */
const leftOn = (s: EventDetail["sessions"][number]) =>
  s.phases ? Math.min(s.left, s.phases.filter((p) => p.state === "on_sale" || p.state === "upcoming").reduce((n, p) => n + p.left, 0)) : s.left;

/** A date that has begun but still takes bookings (the host keeps booking open for latecomers at the door). */
const started = (s: EventDetail["sessions"][number]) => Boolean(s.salesEnd) && new Date(s.startsAt).getTime() <= Date.now();

/** Session picker, ticket counts and total. With Supabase connected the button starts a real booking:
 *  free tickets are confirmed at once, paid ones go to checkout with the seats held. */
/** access: what a link-only event asks for ("code", "guest_list" or "open"); unknown in sample mode, so the code box shows.
 *  paidOpen: false until the Razorpay keys are set on the server; paid tickets then show "Opens soon" and free ones still book. */
export default function BookBox({ event: ev, live, paidOpen, signedIn, path, access, phone }: { event: EventDetail; live: boolean; paidOpen: boolean; signedIn: boolean; path: string; access?: EventAccess; phone?: { verified: string | null; saved: string | null } }) {
  const [state, action, pending] = useActionState(startBooking, {});
  const firstOpen = Math.max(0, ev.sessions.findIndex((s) => leftOn(s) > 0));
  const [si, setSi] = useState(firstOpen);
  const [qty, setQty] = useState<Record<string, number>>({});
  const s = ev.sessions[si];
  const venue = ev.venueIsPrivate || !ev.venueName ? ev.area : `${ev.venueName}, ${ev.area}`;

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
  // phase mode: only the phase on sale can be booked, up to what it has left
  const phases = s.phases;
  const current = phases?.find((p) => p.state === "on_sale");
  // the host may open booking later than the event goes on sale (the database refuses earlier bookings too)
  const opens = ev.bookingOpensAt && new Date(ev.bookingOpensAt).getTime() > Date.now() ? ev.bookingOpensAt : null;
  const cap = opens ? 0 : Math.min(ev.maxPerBooking, leftOn(s), current ? current.left : Infinity);
  const tiers = phases ? ev.tiers.filter((t) => t.id === current?.tierId) : [...ev.tiers].sort((a, b) => a.pricePaise - b.pricePaise);
  const tickets = tiers.reduce((sum, t) => sum + (qty[t.id] ?? 0) * t.pricePaise, 0);
  // The fee amount is shown here, not only at checkout, so the price is not "drip pricing" (2023 dark patterns guidelines).
  const fees = tiers.reduce((sum, t) => sum + (qty[t.id] ?? 0) * feePaise(t.pricePaise), 0);
  const add = (id: string, d: number) => setQty((q) => ({ ...q, [id]: Math.max(0, (q[id] ?? 0) + d) }));

  return (
    // onSubmit sends the form ourselves, so React does not clear the code and answers when the booking comes back with an error
    <form className="book" id="book" aria-labelledby="book-h" action={action}
      onSubmit={(e) => { e.preventDefault(); const data = new FormData(e.currentTarget); startTransition(() => action(data)); }}>
      <input type="hidden" name="session" value={s.id} />
      <input type="hidden" name="items" value={JSON.stringify(tiers.filter((t) => qty[t.id]).map((t) => ({ tier_id: t.id, qty: qty[t.id] })))} />
      <input type="hidden" name="back" value={path} />
      <h2 id="book-h">Book your spot</h2>
      <p className="sub">{opens ? "Booking has not opened yet." : "Pick a date, then your tickets."}{live && !opens && <> <span className="livepill"><i />Live</span></>}</p>
      {opens && <p className="notice book-opens" role="status"><b>Booking opens {relDay(opens)}, {time(opens)}.</b> Opens in <Countdown to={opens} />.</p>}
      <div className="sess" role="group" aria-label="Dates">
        {ev.sessions.map((x, i) => {
          const [c, label] = spotInfo(leftOn(x), x.capacity);
          return (
            <button key={x.id} type="button" disabled={x.left <= 0} aria-pressed={i === si} onClick={() => { setSi(i); setQty({}); }}>
              <span><b>{relDay(x.startsAt)} · {time(x.startsAt)}</b><small>{started(x) ? `Started · book till ${time(x.salesEnd!)}` : venue}</small></span>
              <span className={`spot ${c}`}>{label}</span>
            </button>
          );
        })}
      </div>
      <div className="bar" title={`${s.capacity - s.left} of ${s.capacity} booked`}><i style={{ width: `${Math.round(((s.capacity - leftOn(s)) / s.capacity) * 100)}%` }} /></div>
      {ev.privacy === "link_only" && access === "guest_list" && (
        <p className="notice invite" role="note"><b>Invite only.</b> Book with the phone number or email the host invited.</p>
      )}
      {ev.privacy === "link_only" && (access === undefined || access === "code") && (
        <label className="invite">
          <span>Invite code <small className="muted">(if the host gave you one)</small></span>
          <input name="invite" autoComplete="off" maxLength={20} placeholder="e.g. ROOF24" />
        </label>
      )}
      {phases && <PhaseInfo phases={phases} tiers={ev.tiers} current={current} open={!opens} />}
      {tiers.map((t) => {
        const q = qty[t.id] ?? 0;
        return (
          <div className="tier" key={t.id}>
            <div className="t"><b>{t.name}</b>{current ? <small>{current.left} left at this price</small> : t.note && <small>{t.note}</small>}</div>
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
      {opens ? (
        <button type="button" className="btn block" disabled>Booking opens {relDay(opens)}, {time(opens)}</button>
      ) : !live ? (
        <button type="button" className="btn block" disabled>{n ? "Booking opens soon" : "Select tickets"}</button>
      ) : !signedIn ? (
        <Link className="btn block" href={`/signin?next=${encodeURIComponent(path)}`}>Sign in to book</Link>
      ) : (
        <button type="submit" className="btn block" disabled={!n || pending || leftOn(s) <= 0}>
          {!n ? "Select tickets" : pending ? "Holding your spots…" : tickets === 0 ? "Book for free" : "Continue to checkout"}
        </button>
      )}
      <p className="sub book-fine">
        {leftOn(s) <= 0 ? "This session is sold out." : `${paidOpen ? "Pay securely online by UPI, card or netbanking when you book. " : ""}${ev.maxPerBooking === 1 ? "One ticket per person." : `Up to ${ev.maxPerBooking} tickets per booking.`}`}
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

/** Phase mode: the countdown to the next price and every phase in order (sold-out and ended ones crossed out). */
function PhaseInfo({ phases, tiers, current, open }: { phases: Phase[]; tiers: Tier[]; current?: Phase; open: boolean }) {
  const tier = (p: Phase) => tiers.find((t) => t.id === p.tierId);
  const next = current && phases[phases.indexOf(current) + 1];
  const nextTier = next && tier(next);
  return (
    <div className="phases">
      {open && current && nextTier && (
        <p className="phase-next" role="status">
          {current.endsAt
            ? <>Price goes up to <b>{inr(nextTier.pricePaise)}</b> in <Countdown to={current.endsAt} /> or when these {current.left} are gone</>
            : <>Price goes up to <b>{inr(nextTier.pricePaise)}</b> when these {current.left} are gone</>}
        </p>
      )}
      <ol className="phase-list">
        {phases.map((p) => {
          const t = tier(p);
          const done = p.state === "ended" || p.state === "sold_out";
          return (
            <li key={p.tierId} className={p.state}>
              <span>{t?.name}</span>
              <span className="pr">{t && inr(t.pricePaise)}</span>
              <small>{p.state === "on_sale" ? (open ? "On sale now" : "First") : p.state === "sold_out" ? "Sold out" : p.state === "ended" ? "Ended" : "Next"}</small>
              {done && <span className="sr-only"> (closed)</span>}
            </li>
          );
        })}
      </ol>
    </div>
  );
}

/** Live "1d 04h 20m 10s" countdown; at zero it reloads the page data so the next phase shows. */
function Countdown({ to }: { to: string }) {
  const router = useRouter();
  const end = new Date(to).getTime();
  const [now, setNow] = useState<number | null>(null); // null until mounted, so server and browser render the same
  useEffect(() => {
    setNow(Date.now());
    const id = setInterval(() => setNow(Date.now()), 1000);
    return () => clearInterval(id);
  }, []);
  const ms = now === null ? null : end - now;
  useEffect(() => { if (ms !== null && ms <= 0) router.refresh(); }, [ms !== null && ms <= 0, router]); // eslint-disable-line react-hooks/exhaustive-deps
  if (ms === null) return <b>…</b>;
  const s = Math.max(0, Math.floor(ms / 1000));
  const d = Math.floor(s / 86400), h = Math.floor((s % 86400) / 3600), m = Math.floor((s % 3600) / 60), sec = s % 60;
  const pad = (x: number) => String(x).padStart(2, "0");
  return <b className="countdown">{d > 0 ? `${d}d ` : ""}{pad(h)}h {pad(m)}m {pad(sec)}s</b>;
}
