import Link from "next/link";
import { eventHref } from "@/components/EventCard";
import { PosterArt } from "@/components/Poster";
import { soonNote } from "@/lib/format";
import type { EventSummary } from "@/lib/types";

/** One slim row of coming-soon events that scrolls sideways, right under the banner.
 *  "Interested" opens the event page, where the I'm interested button and its consent tick live. */
export default function SoonStrip({ events }: { events: EventSummary[] }) {
  if (!events.length) return null;
  return (
    <div className="wrap soon-strip">
      <div className="soon-head"><b>🔔 Dates announced soon</b><span className="muted">Dates not fixed yet. Tap Interested and we&apos;ll text you when they are.</span></div>
      <div className="soon-row">
        {events.slice(0, 10).map((e) => (
          <div className="soon-item" key={e.id}>
            <Link className="soon-thumb" href={eventHref(e)} tabIndex={-1} aria-hidden="true"><PosterArt {...e} /></Link>
            <div className="soon-text">
              <Link href={eventHref(e)}><b>{e.title}</b></Link>
              <small><span className="tba">DATE TBA</span>{soonNote(e.announceText)}</small>
            </div>
            <Link className="btn small" href={`${eventHref(e)}#interest`} aria-label={`I'm interested in ${e.title}`}>Interested</Link>
          </div>
        ))}
      </div>
    </div>
  );
}
