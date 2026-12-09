import Link from "next/link";
import EventRow from "@/components/host/EventRow";
import { inr } from "@/lib/format";
import { hostEvents, hostHasPhone, requireHost } from "@/lib/host";
import { hostRatings } from "@/lib/reviews";
import { SITE } from "@/lib/site";

export const metadata = { title: "Host dashboard", robots: { index: false } };

/** Host dashboard: every event of the signed-in host with spots booked, ticket sales and check-ins. */
export default async function Page({ searchParams }: { searchParams: Promise<{ welcome?: string }> }) {
  const me = await requireHost("/host");
  const welcome = (await searchParams).welcome === "1";
  const [events, hasPhone, rated] = await Promise.all([hostEvents(), hostHasPhone(me), hostRatings()]);
  const live = events.filter((e) => e.status === "published" && e.nextStart);
  const totals = {
    upcoming: live.length,
    booked: live.reduce((n, e) => n + e.sold, 0),
    sales: events.reduce((n, e) => n + e.ticketPaise, 0),
  };
  return (
    <>
      <section className="pagehead">
        <div className="wrap hd-head">
          <div><span className="badge">Host dashboard</span><h1>{me.host.name}</h1><p>Your events, bookings and guest lists.</p></div>
          <Link className="btn" href="/host/events/new">+ New event</Link>
        </div>
      </section>
      <div className="wrap host-page hd">
        {welcome && <p className="booked-banner" role="status"><b>Your host profile is ready.</b> Add your first event below. We check new hosts by hand: your events show to guests once we have called or messaged you and verified your profile.</p>}
        {me.host.status === "pending" && !welcome && (
          <p className="notice cat-note">We are checking your host profile. Your events show to guests once you are verified; until then you can get up to {SITE.newHostEventLimit} events ready.</p>
        )}
        {!hasPhone && (
          <p className="book-error" role="alert"><b>Add your mobile number.</b> Your events can only go on sale once we can reach you. <Link className="hostlink" href="/account#host">Add it on your account page</Link></p>
        )}
        {me.host.status === "paused" && <p className="book-error">Hosting is paused for your account. Write to us if you think this is a mistake.</p>}

        <div className="hd-totals">
          <div className="panel"><small>Events on sale</small><b>{totals.upcoming}</b></div>
          <div className="panel"><small>Spots booked (upcoming)</small><b>{totals.booked}</b></div>
          <div className="panel"><small>Ticket sales (all time)</small><b>{totals.sales ? inr(totals.sales) : "₹0"}</b></div>
          <Link className="panel hd-rating" href="/host/ratings"><small>Guest rating</small>
            <b>{rated.avg != null && rated.count ? <>★ {rated.avg.toFixed(1)}</> : "—"}</b>
            <small>{rated.count ? `${rated.count} ${rated.count === 1 ? "rating" : "ratings"} · see all` : "No ratings yet"}</small></Link>
        </div>

        {events.length ? (
          <ul className="hd-list">{events.map((e) => <EventRow key={e.id} e={e} />)}</ul>
        ) : (
          <div className="empty panel hd-empty">
            <p className="empty-big">No events yet.</p>
            <p>Add your first workshop or event. Save it as a draft and put it on sale when you are ready.</p>
            <div className="empty-actions center"><Link className="btn" href="/host/events/new">+ New event</Link></div>
          </div>
        )}
        <p className="muted fine">Payouts and online payments open soon. <Link className="hostlink" href={`/h/${me.host.slug}`}>Your public page</Link> · <Link className="hostlink" href="/policies/host-terms">Host agreement</Link></p>
      </div>
    </>
  );
}
