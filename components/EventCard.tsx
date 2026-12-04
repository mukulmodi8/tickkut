import Link from "next/link";
import { inr, relDay, soonNote } from "@/lib/format";
import type { EventSummary } from "@/lib/types";
import Glare from "./fx/Glare";
import { PosterArt } from "./Poster";

export function eventHref(e: Pick<EventSummary, "slug" | "code" | "privacy">) {
  return e.privacy === "public" ? `/events/${e.slug}` : `/e/${e.code}`;
}

/** Poster card for the grids. Coming-soon events say "Date to be announced" instead of a date and price. */
export default function EventCard({ event: e }: { event: EventSummary }) {
  const soon = e.status === "coming_soon";
  return (
    <Link href={eventHref(e)} className="card" aria-label={soon ? `${e.title} (coming soon)` : e.title}>
      <span className="poster">
        <PosterArt {...e} />
        <span className="strip">
          {soon ? <span>Date to be announced</span> : <>
            <span>{relDay(e.nextStart)}</span>
            <span>{e.fromPaise === 0 ? <b>Free</b> : <>from <b>{inr(e.fromPaise)}</b></>}</span>
          </>}
        </span>
        <Glare />
      </span>
      <h3>{e.title}</h3>
      <p>
        {!soon && e.host.verified && <><span className="vtick">✓ Verified</span> · </>}
        {e.category} · {e.area}{soon && soonNote(e.announceText) ? ` · expected ${soonNote(e.announceText)}` : ""}
      </p>
    </Link>
  );
}
