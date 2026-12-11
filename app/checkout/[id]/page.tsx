import Link from "next/link";
import { notFound, redirect } from "next/navigation";
import HoldTimer from "@/components/booking/HoldTimer";
import PayButton from "@/components/booking/PayButton";
import { cancelBooking } from "@/lib/actions/booking";
import { currentUser } from "@/lib/auth";
import { myBooking } from "@/lib/bookings";
import { inr, longDate, time } from "@/lib/format";

export const metadata = { title: "Checkout", robots: { index: false } };

/** Checkout: what you are buying, the convenience fee (shown here, not on the event page) and the total.
 *  The seats stay held until the timer runs out. Paying online arrives with Razorpay (phase 4). */
export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!(await currentUser())) redirect(`/signin?next=/checkout/${id}`);
  const b = await myBooking(id);
  if (!b) notFound();
  if (b.state === "confirmed") redirect(`/bookings?new=${b.id}`);

  const count = b.items.reduce((n, i) => n + i.qty, 0);

  return (
    <div className="wrap checkout">
      <h1>Checkout</h1>
      <div className="co-grid">
        <section className="co-card">
          <span className="kicker">{b.event.kind === "workshop" ? "Workshop" : "Event"} · by {b.event.hostName}</span>
          <h2>{b.event.title}</h2>
          <p className="co-when">{longDate(b.startsAt)} · {time(b.startsAt)}</p>
          <p className="muted">{b.event.venue === b.event.area ? b.event.area : `${b.event.venue}, ${b.event.area}`}, {b.event.city}</p>
          <Link className="hostlink" href={b.eventPath}>Change date or tickets</Link>
        </section>

        <section className="co-card co-sum" aria-labelledby="sum-h">
          <h2 id="sum-h">Price details</h2>
          {b.state === "awaiting_payment" && b.holdExpiresAt && <HoldTimer until={b.holdExpiresAt} />}
          <dl className="co-lines">
            {b.items.map((i) => (
              <div key={i.name}><dt>{i.name} × {i.qty}</dt><dd>{inr(i.unitPaise * i.qty)}</dd></div>
            ))}
            {b.feePaise > 0 && (
              <div><dt>Convenience fee</dt><dd>{inr(b.feePaise)}</dd></div>
            )}
            <div className="co-total"><dt>Total ({count} {count === 1 ? "ticket" : "tickets"})</dt><dd>{inr(b.totalPaise)}</dd></div>
          </dl>

          {b.state === "awaiting_payment" ? (
            <>
              <PayButton bookingId={b.id} label={`Pay ${inr(b.totalPaise)}`} />
              <p className="notice co-note">Pay with UPI, card or netbanking in Razorpay&apos;s secure window. Your spots stay held until the timer runs out.</p>
              <form action={cancelBooking}>
                <input type="hidden" name="booking" value={b.id} />
                <input type="hidden" name="back" value={b.eventPath} />
                <button type="submit" className="linkbtn">Cancel and release my spots</button>
              </form>
            </>
          ) : (
            <>
              <p className="notice co-note">
                {b.state === "refund_due"
                  ? "Your payment came in after your spots were released and the date filled up, so we could not book you. You get a full refund."
                  : <>{b.state === "expired" ? "The time to pay ran out, so your spots were released." : "This checkout was cancelled."} Nothing was charged.</>}
              </p>
              <Link className="btn block" href={b.eventPath}>Book again</Link>
            </>
          )}
          <p className="co-fine">By paying you agree to the <Link href="/policies/terms">attendee terms</Link> and the <Link href="/policies/refunds">cancellation policy</Link>, and you have read the <Link href="/policies/privacy">privacy policy</Link>.</p>
        </section>
      </div>
    </div>
  );
}
