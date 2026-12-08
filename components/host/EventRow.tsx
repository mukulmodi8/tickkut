import Link from "next/link";
import { inr, relDay, time } from "@/lib/format";
import { STATUS_LABEL, type HostEventRow } from "@/lib/host";
import QrButton from "./QrButton";

/** One event on the host dashboard: status, next date, spots booked, sales, check-ins and quick links. */
export default function EventRow({ e }: { e: HostEventRow }) {
  const live = e.status === "published" && e.nextStart;
  const past = e.status === "published" && !e.nextStart;
  const label = past ? "Past" : STATUS_LABEL[e.status];
  const tone = live ? "on" : e.status === "coming_soon" ? "soon" : e.status === "draft" ? "draft" : "off";
  const pct = e.capacity ? Math.min(100, Math.round((e.sold / e.capacity) * 100)) : 0;
  const link = e.privacy === "public" ? `/events/${e.slug}` : `/e/${e.code}`;
  return (
    <li className="hd-row">
      <span className="hd-swatch" style={{ background: `linear-gradient(140deg, ${e.colors[0]}, ${e.colors[1]} 60%, ${e.colors[2]})` }} aria-hidden="true" />
      <div className="hd-main">
        <div className="hd-top">
          <span className={`hd-status ${tone}`}>{label}</span>
          {e.privacy === "link_only" && <span className="hd-status off">Link only</span>}
        </div>
        <h3><Link href={`/host/events/${e.id}`}>{e.title}</Link></h3>
        <p className="muted">
          {live ? <>Next: {relDay(e.nextStart!)}, {time(e.nextStart!)}{e.dates > 1 && <> · {e.dates} dates</>}</>
            : e.status === "coming_soon" ? <>Dates announced {e.announceText || "soon"} · {e.interest} interested</>
            : e.status === "draft" ? "Not visible to guests yet"
            : e.lastStart ? <>Last date {relDay(e.lastStart)}</> : "No dates"}
        </p>
        {live && (
          <div className="hd-meter" title={`${e.sold} of ${e.capacity} spots booked`}>
            <span style={{ width: `${pct}%` }} />
          </div>
        )}
      </div>
      <dl className="hd-nums">
        <div><dt>Booked</dt><dd>{live ? <>{e.sold}<small>/{e.capacity}</small></> : e.soldTotal}</dd></div>
        <div><dt>Ticket sales</dt><dd>{e.ticketPaise ? inr(e.ticketPaise) : "₹0"}</dd></div>
        <div><dt>Checked in</dt><dd>{e.checkedIn}</dd></div>
      </dl>
      <div className="hd-actions">
        <Link className="btn small ghost" href={`/host/events/${e.id}`}>Edit</Link>
        {(e.soldTotal > 0 || live) && <Link className="btn small ghost" href={`/host/events/${e.id}/guests`}>Guests</Link>}
        {live && <Link className="btn small" href={`/host/events/${e.id}/checkin`}>Check-in</Link>}
        {(live || e.status === "coming_soon") && <QrButton code={e.code} title={e.title} />}
        {(live || e.status === "coming_soon") && <Link className="hostlink" href={link} target="_blank">View page</Link>}
      </div>
    </li>
  );
}
