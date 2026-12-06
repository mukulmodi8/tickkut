import type { Metadata } from "next";
import { notFound } from "next/navigation";
import EventView from "@/components/event/EventView";
import PastEventView from "@/components/event/PastEventView";
import { eventBySlug, pastEventBySlug } from "@/lib/data";
import { shortDate } from "@/lib/format";
import { eventLd, ldJson, placeOf } from "@/lib/seo";

type Props = { params: Promise<{ slug: string }> };

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const slug = (await params).slug;
  const e = await eventBySlug(slug);
  if (e) {
    const where = placeOf(e);
    const when = e.nextStart ? ` · ${shortDate(e.nextStart).replace(",", "")}` : "";
    return {
      title: `${e.title} in ${where}${when}`,
      description: e.tagline || `${e.kind === "workshop" ? "Workshop" : "Event"} in ${where}, hosted by ${e.hostDetail.name}. See dates and book on Tickkut.`,
      alternates: { canonical: `/events/${e.slug}` },
    };
  }
  const p = await pastEventBySlug(slug);
  if (!p) return {};
  // the page stays for old links, but search engines should list the upcoming events instead
  return { title: `${p.title} in ${placeOf(p)} (ended)`, alternates: { canonical: `/events/${p.slug}` }, robots: { index: false, follow: true } };
}

export default async function Page({ params }: Props) {
  const slug = (await params).slug;
  const event = await eventBySlug(slug);
  if (!event) {
    const past = await pastEventBySlug(slug);
    if (!past) notFound();
    return <PastEventView event={past} />;
  }
  const ld = eventLd(event);
  return (
    <>
      {ld.length > 0 && <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: ldJson(ld) }} />}
      <EventView event={event} />
    </>
  );
}
