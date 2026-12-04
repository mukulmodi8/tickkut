import type { Metadata } from "next";
import { notFound, permanentRedirect } from "next/navigation";
import EventView from "@/components/event/EventView";
import { eventByCode } from "@/lib/data";

// Short shareable link: tickkut.com/e/<code>. Public events forward to their full page;
// link-only events are shown only here, and are kept out of search engines.
type Props = { params: Promise<{ code: string }> };

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const e = await eventByCode((await params).code);
  if (!e) return {};
  return { title: e.title, description: e.tagline, robots: e.privacy === "public" ? undefined : { index: false, follow: false } };
}

export default async function Page({ params }: Props) {
  const code = (await params).code;
  if (!/^[a-z0-9]{6,12}$/.test(code)) notFound();
  const event = await eventByCode(code);
  if (!event) notFound();
  if (event.privacy === "public") permanentRedirect(`/events/${event.slug}`);
  return <EventView event={event} />;
}
