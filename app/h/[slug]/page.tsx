import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";
import EventCard from "@/components/EventCard";
import { TrustRow } from "@/components/event/HostCard";
import ShareButton from "@/components/ShareButton";
import { hostPage } from "@/lib/data";

type Props = { params: Promise<{ slug: string }> };

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const p = await hostPage((await params).slug);
  return p ? { title: p.host.name, description: p.host.about } : {};
}

export default async function Page({ params }: Props) {
  const page = await hostPage((await params).slug);
  if (!page) notFound();
  const { host, events } = page;
  const dated = events.filter((e) => e.status === "published" && e.nextStart).sort((a, b) => a.nextStart.localeCompare(b.nextStart));
  const soon = events.filter((e) => e.status === "coming_soon");
  return (
    <>
      <section className="pagehead">
        <div className="wrap">
          <span className="badge">Host on Tickkut</span>
          <h1>{host.name}</h1>
          <TrustRow host={host} />
          <p>{host.city} · {dated.length ? `${dated.length} upcoming ${dated.length === 1 ? "event" : "events"}` : "No dates out right now"}</p>
          {host.about && <p className="host-about">{host.about}</p>}
          <ShareButton path={`/h/${host.slug}`} title={`${host.name} on Tickkut`} label="Share this page" />
        </div>
      </section>
      {dated.length > 0 && (
        <section className="wrap section" aria-labelledby="host-ev">
          <div className="sec-head"><h2 id="host-ev">Book now</h2></div>
          <div className="grid">{dated.map((e) => <EventCard key={e.id} event={e} />)}</div>
        </section>
      )}
      {soon.length > 0 && (
        <section className="wrap section soon-section" aria-labelledby="host-soon">
          <div className="sec-head"><h2 id="host-soon">Coming soon</h2><span className="muted">Tap one and press &quot;I&apos;m interested&quot; to get a text when the date is out.</span></div>
          <div className="grid">{soon.map((e) => <EventCard key={e.id} event={e} />)}</div>
        </section>
      )}
      {!dated.length && !soon.length && (
        <section className="wrap section">
          <div className="empty"><p className="empty-big">Nothing on right now.</p><p>Check back soon, or see what else is happening.</p><Link className="btn" href="/">Explore events</Link></div>
        </section>
      )}
    </>
  );
}
