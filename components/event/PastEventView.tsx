import Link from "next/link";
import EventCard from "@/components/EventCard";
import { listEvents } from "@/lib/data";
import { longDate } from "@/lib/format";
import { dated, slugify } from "@/lib/seo";
import type { PastEvent } from "@/lib/types";

/** An event page after the event: says it is over and points to what is coming up in the same city. */
export default async function PastEventView({ event: e }: { event: PastEvent }) {
  const upcoming = dated(await listEvents(e.city));
  const same = upcoming.filter((x) => x.category === e.category);
  const show = [...same, ...upcoming.filter((x) => x.category !== e.category)].slice(0, 6);
  return (
    <>
      <section className="pagehead">
        <div className="wrap">
          <span className="badge">{e.status === "cancelled" ? "Cancelled" : "This event has ended"}</span>
          <h1>{e.title}</h1>
          <p>
            {e.area ? `${e.area}, ` : ""}{e.city}
            {e.lastStart ? ` · ${e.status === "cancelled" ? "was planned for" : "last held on"} ${longDate(e.lastStart)}` : ""}
            {" · by "}<Link className="hostlink" href={`/h/${e.host.slug}`}>{e.host.name}</Link>
          </p>
        </div>
      </section>
      <section className="wrap section" aria-labelledby="up-h">
        <div className="sec-head">
          <h2 id="up-h">{show.length ? `Coming up in ${e.city}` : `Nothing else is on in ${e.city} right now`}</h2>
          <Link className="hostlink" href={`/${slugify(e.city)}`}>See all in {e.city}</Link>
        </div>
        {show.length > 0 && <div className="grid">{show.map((x) => <EventCard key={x.id} event={x} />)}</div>}
        <p className="muted">Want to know when {e.host.name} runs it again? <Link className="hostlink" href={`/h/${e.host.slug}`}>See their page</Link>.</p>
      </section>
    </>
  );
}
