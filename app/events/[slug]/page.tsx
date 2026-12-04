import type { Metadata } from "next";
import { notFound } from "next/navigation";
import EventView from "@/components/event/EventView";
import { eventBySlug } from "@/lib/data";

type Props = { params: Promise<{ slug: string }> };

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const e = await eventBySlug((await params).slug);
  return e ? { title: e.title, description: e.tagline, alternates: { canonical: `/events/${e.slug}` } } : {};
}

export default async function Page({ params }: Props) {
  const event = await eventBySlug((await params).slug);
  if (!event) notFound();
  return <EventView event={event} />;
}
