import KeepLines from "@/components/KeepLines";
import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";
import EventCard from "@/components/EventCard";
import Reviews from "@/components/Reviews";
import { InstagramLink, TrustRow } from "@/components/event/HostCard";
import ShareButton from "@/components/ShareButton";
import { hostPage, hostPagePreview } from "@/lib/data";
import { hostReviews } from "@/lib/reviews";
import { dated } from "@/lib/seo";

type Props = { params: Promise<{ slug: string }> };

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const p = await hostPage((await params).slug);
  if (!p) return { robots: { index: false } }; // not found, or a preview of a host that is not approved yet
  const { host } = p;
  return {
    title: `${host.name}, ${host.city}: workshops & events`,
    description: host.about || `Upcoming workshops and events by ${host.name} in ${host.city}. Book on Tickkut.`,
    alternates: { canonical: `/h/${host.slug}` },
  };
}

export default async function Page({ params }: Props) {
  const slug = (await params).slug;
  const [found, reviews] = await Promise.all([hostPage(slug), hostReviews(slug)]);
  // not approved yet: only the host and the owner can open it, as a preview
  const page = found ?? await hostPagePreview(slug);
  if (!page) notFound();
  const preview = !found;
  const { host, events } = page;
  const upcoming = dated(events);
  const soon = events.filter((e) => e.status === "coming_soon");
  return (
    <>
      <section className="pagehead">
        <div className="wrap">
          {preview && <p className="notice" role="note"><b>Preview.</b> Only you can see this page. Guests see it once Tickkut has checked and approved this host.</p>}
          <span className="badge">Host on Tickkut</span>
          <h1>{host.name}</h1>
          <TrustRow host={host} />
          <p>{host.city} · {upcoming.length ? `${upcoming.length} upcoming ${upcoming.length === 1 ? "event" : "events"}` : "No dates out right now"}</p>
          {host.about && <KeepLines className="host-about" text={host.about} />}
          {host.instagram && <p><InstagramLink handle={host.instagram} /></p>}
          <ShareButton path={`/h/${host.slug}`} title={`${host.name} on Tickkut`} label="Share this page" />
        </div>
      </section>
      {upcoming.length > 0 && (
        <section className="wrap section" aria-labelledby="host-ev">
          <div className="sec-head"><h2 id="host-ev">Book now</h2></div>
          <div className="grid">{upcoming.map((e) => <EventCard key={e.id} event={e} />)}</div>
        </section>
      )}
      {soon.length > 0 && (
        <section className="wrap section soon-section" aria-labelledby="host-soon">
          <div className="sec-head"><h2 id="host-soon">Coming soon</h2><span className="muted">Tap one and press &quot;I&apos;m interested&quot; to get a text when the date is out.</span></div>
          <div className="grid">{soon.map((e) => <EventCard key={e.id} event={e} />)}</div>
        </section>
      )}
      {reviews.length > 0 && (
        <section className="wrap section" aria-labelledby="host-rev">
          <div className="sec-head"><h2 id="host-rev">What guests say</h2><span className="muted">Only guests who were checked in at the door can rate.</span></div>
          <Reviews reviews={reviews} hostName={host.name} />
        </section>
      )}
      {!upcoming.length && !soon.length && (
        <section className="wrap section">
          <div className="empty"><p className="empty-big">Nothing on right now.</p><p>Check back soon, or see what else is happening.</p><Link className="btn" href="/">Explore events</Link></div>
        </section>
      )}
    </>
  );
}
