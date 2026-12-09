import Link from "next/link";
import ReplyBox from "@/components/host/ReplyBox";
import { reportRating } from "@/lib/actions/host";
import { longDate } from "@/lib/format";
import { requireHost } from "@/lib/host";
import { hostRatings } from "@/lib/reviews";
import { SITE } from "@/lib/site";

export const metadata = { title: "Guest ratings", robots: { index: false } };

/** Every rating of the host's events, with a public reply box and "Report to Tickkut". Hosts cannot hide ratings. */
export default async function Page() {
  const me = await requireHost("/host/ratings");
  const { avg, count, minShow, ratings } = await hostRatings();
  return (
    <>
      <section className="pagehead">
        <div className="wrap"><span className="badge">Host dashboard</span><h1>Guest ratings</h1>
          <p>{count ? <>★ {avg?.toFixed(1)} from {count} {count === 1 ? "rating" : "ratings"}</> : "No ratings yet"}
            {count > 0 && count < minShow ? ` · your score shows on your page from ${minShow} ratings` : ""}</p></div>
      </section>
      <div className="wrap host-page">
        <p className="muted fine">Guests you checked in at the door can rate your event for {SITE.ratingDays} days after it, and we email them the day after.
          Reviews show on <Link className="hostlink" href={`/h/${me.host.slug}`}>your public page</Link>. You can reply once to each, in public.
          You cannot remove a rating, but you can report one that is abusive, fake or shares personal details, and we will look at it.</p>
        {ratings.length === 0 ? (
          <div className="empty panel"><p className="empty-big">No ratings yet.</p><p>Check your guests in at the door (Door check-in on each event), so they can rate you after.</p></div>
        ) : (
          <ul className="reviews hr-list">
            {ratings.map((r) => (
              <li key={r.id} className={`review${r.hidden ? " hr-hidden" : ""}`}>
                <div className="review-top">
                  <span className="rate-stars-show" aria-label={`${r.stars} out of 5 stars`}>{"★".repeat(r.stars)}<i>{"★".repeat(5 - r.stars)}</i></span>
                  <b>{r.name}</b><small className="muted">· {r.eventTitle}, {longDate(r.startsAt)}</small>
                  {r.hidden && <small className="hd-status off">Hidden by Tickkut</small>}
                </div>
                {r.tags.length > 0 && <p className="review-tags">{r.tags.map((t) => <span key={t}>{t}</span>)}</p>}
                {r.review && <p className="review-text">{r.review}</p>}
                {r.hostReply && <p className="review-reply"><b>Your reply:</b> {r.hostReply}</p>}
                <div className="hr-acts">
                  <ReplyBox rating={r.id} reply={r.hostReply} />
                  {r.reported ? <small className="muted">Reported. We will look at it.</small> : (
                    <form action={reportRating}>
                      <input type="hidden" name="rating" value={r.id} />
                      <button className="linkish">Report to Tickkut</button>
                    </form>
                  )}
                </div>
              </li>
            ))}
          </ul>
        )}
        <p><Link className="hostlink" href="/host">← Dashboard</Link></p>
      </div>
    </>
  );
}
