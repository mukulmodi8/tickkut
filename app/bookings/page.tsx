import Link from "next/link";
import { currentUser } from "@/lib/auth";
import { cancelFreeBooking } from "@/lib/actions/booking";
import { myBookings, type MyBooking } from "@/lib/bookings";
import GoingCard from "@/components/booking/GoingCard";
import RateBox from "@/components/booking/RateBox";
import TearStub from "@/components/fx/TearStub";
import { inr, longDate, time } from "@/lib/format";

export const metadata = { title: "My bookings" };

function Ticket({ b, fresh }: { b: MyBooking; fresh: boolean }) {
  const count = b.items.reduce((n, i) => n + i.qty, 0);
  return (
    <div>
      {fresh && <TearStub bookingId={b.id} admit={count} />}
      <article className={`ticket${fresh ? " fresh" : ""}`} id={`b-${b.id}`}>
      <div className="tk-main">
        <span className="kicker">{longDate(b.startsAt)} · {time(b.startsAt)}</span>
        <h3><Link href={b.eventPath}>{b.event.title}</Link></h3>
        <p className="muted">by {b.event.hostName}</p>
        <p className="tk-where">{b.event.address ?? (b.event.venue === b.event.area ? b.event.area : `${b.event.venue}, ${b.event.area}`)}, {b.event.city}</p>
        {b.event.directions && <p className="muted">How to reach: {b.event.directions}</p>}
        {!b.sessionCancelled && <Link className="hostlink tk-going" href={`/bookings?going=${b.id}#going`}>Share &quot;I&apos;m going&quot;</Link>}
        <p className="tk-items">{b.items.map((i) => `${i.qty} × ${i.name}`).join(" · ")}{b.totalPaise > 0 && <> · Paid {inr(b.totalPaise)}</>}</p>
        {b.sessionCancelled && <p className="book-error">The host cancelled this date. Your refund is on its way.</p>}
        {b.ticketPaise === 0 && new Date(b.startsAt).getTime() > Date.now() && (
          <details className="tk-cancel">
            <summary>Can&apos;t come?</summary>
            <form action={cancelFreeBooking}>
              <input type="hidden" name="booking" value={b.id} />
              <span className="muted">Give your {count === 1 ? "spot" : `${count} spots`} back so someone else can come.</span>
              <button type="submit" className="btn small ghost">Cancel my booking</button>
            </form>
          </details>
        )}
      </div>
      <div className="tk-stub" style={{ background: `linear-gradient(160deg, ${b.event.colors[0]}, ${b.event.colors[1]})` }}>
        {/* eslint-disable-next-line @next/next/no-img-element */}
        {!b.sessionCancelled && <img className="tk-qr" src={`/q/${b.entryCode}.png`} width={120} height={120} alt={`QR code for entry code ${b.entryCode}`} />}
        <small>Entry code</small>
        <b>{b.entryCode}</b>
        <small>{count} {count === 1 ? "person" : "people"}</small>
      </div>
      </article>
    </div>
  );
}

function Row({ b }: { b: MyBooking }) {
  const label = { awaiting_payment: "Waiting for payment", expired: "Time ran out", cancelled: "Cancelled", refunded: "Refunded", refund_due: "Refund on its way", confirmed: "Attended" }[b.state];
  return (
    <li className="bk-row">
      <span><b>{b.event.title}</b><small>{longDate(b.startsAt)} · {time(b.startsAt)}</small></span>
      {b.state === "awaiting_payment"
        ? <Link className="btn small" href={`/checkout/${b.id}`}>Finish booking</Link>
        : <span className={`bk-state ${b.state}`}>{label}</span>}
    </li>
  );
}

/** My bookings. Signed out: sign in or create an account. Signed in: tickets with entry codes, then the rest. */
export default async function Page({ searchParams }: { searchParams: Promise<{ new?: string; going?: string; released?: string }> }) {
  const [me, sp] = await Promise.all([currentUser(), searchParams]);
  const all = me ? await myBookings() : [];
  const now = Date.now();
  const upcoming = all.filter((b) => b.state === "confirmed" && new Date(b.startsAt).getTime() > now - 6 * 36e5)
    .sort((a, b) => a.startsAt.localeCompare(b.startsAt));
  const waiting = all.filter((b) => b.state === "awaiting_payment");
  const past = all.filter((b) => !upcoming.includes(b) && !waiting.includes(b) && b.state !== "expired" && b.state !== "cancelled");
  const toRate = all.filter((b) => b.canRate).sort((a, b) => b.startsAt.localeCompare(a.startsAt));
  const fresh = upcoming.find((b) => b.id === sp.new);
  const going = upcoming.find((b) => b.id === (sp.going ?? sp.new) && !b.sessionCancelled);

  return (
    <>
      <section className="pagehead">
        <div className="wrap"><h1>My <span>bookings</span></h1><p>Your tickets, entry codes and past events, in one place.</p></div>
      </section>
      <div className="wrap host-page">
        {!me ? (
          <div className="host-doors">
            <div className="panel">
              <h2>Already booked with us?</h2>
              <p className="muted">Sign in with the Google account, mobile number or email you booked with to see your tickets.</p>
              <Link className="btn" href="/signin?next=/bookings">Sign in</Link>
            </div>
            <div className="panel">
              <h2>New to Tickkut?</h2>
              <p className="muted">Create a free account in a minute. Your tickets are saved here, and you get a message before each event.</p>
              <Link className="btn ghost" href="/signin?as=signup&next=/bookings">Sign up</Link>
            </div>
          </div>
        ) : (
          <>
            {fresh && (
              <p className="booked-banner" role="status">You&apos;re booked for <b>{fresh.event.title}</b>! Show the QR code or entry code at the door.</p>
            )}
            {going && <div id="going"><GoingCard code={going.event.code} startsAt={going.startsAt} title={going.event.title} isPublic={going.event.privacy === "public"} /></div>}
            {sp.released === "1" && <p className="booked-banner" role="status">Done. Your booking is cancelled and the spots are free for someone else.</p>}
            {toRate.length > 0 && (
              <section className="bk-sec" aria-labelledby="rate-h">
                <h2 id="rate-h">How was it?</h2>
                <div className="rate-list">{toRate.map((b) => <RateBox key={b.id} booking={b.id} title={b.event.title} host={b.event.hostName} rating={b.rating} />)}</div>
              </section>
            )}
            {waiting.length > 0 && (
              <section className="bk-sec">
                <h2>Finish your booking</h2>
                <ul className="bk-list">{waiting.map((b) => <Row key={b.id} b={b} />)}</ul>
              </section>
            )}
            {upcoming.length > 0 ? (
              <section className="bk-sec">
                <h2>Upcoming</h2>
                <div className="tickets">{upcoming.map((b) => <Ticket key={b.id} b={b} fresh={b.id === sp.new} />)}</div>
              </section>
            ) : (
              <div className="empty bookings-empty">
                <p className="empty-big">No upcoming tickets.</p>
                <p>Find something to do this week.</p>
                <Link className="btn ghost" href="/">Explore events</Link>
              </div>
            )}
            {past.length > 0 && (
              <section className="bk-sec">
                <h2>Past</h2>
                <ul className="bk-list">{past.map((b) => <Row key={b.id} b={b} />)}</ul>
              </section>
            )}
            <p className="muted cat-note">Signed in as <b>{me.name || me.email || me.phone}</b>. <Link className="hostlink" href="/account">Your account</Link></p>
          </>
        )}
      </div>
    </>
  );
}
