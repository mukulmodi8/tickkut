import type { Review } from "@/lib/reviews";

const month = (iso: string) => new Date(iso).toLocaleDateString("en-IN", { timeZone: "Asia/Kolkata", month: "short", year: "numeric" });

/** Guest reviews on a host's page: stars, tags, the review and the host's reply. Only guests checked in at the door can rate. */
export default function Reviews({ reviews, hostName }: { reviews: Review[]; hostName: string }) {
  return (
    <ul className="reviews">
      {reviews.map((r) => (
        <li key={r.id} className="review">
          <div className="review-top">
            <span className="rate-stars-show" aria-label={`${r.stars} out of 5 stars`}>{"★".repeat(r.stars)}<i>{"★".repeat(5 - r.stars)}</i></span>
            <b>{r.name}</b><small className="muted">· {r.eventTitle} · {month(r.createdAt)}</small>
          </div>
          {r.tags.length > 0 && <p className="review-tags">{r.tags.map((t) => <span key={t}>{t}</span>)}</p>}
          {r.review && <p className="review-text">{r.review}</p>}
          {r.hostReply && <p className="review-reply"><b>{hostName} replied:</b> {r.hostReply}</p>}
        </li>
      ))}
    </ul>
  );
}
