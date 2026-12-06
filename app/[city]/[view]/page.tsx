import type { Metadata } from "next";
import { notFound } from "next/navigation";
import CityPage, { cityHeading } from "@/components/city/CityPage";
import { CITY_VIEWS, cityBySlug, slugify, type CityView } from "@/lib/seo";

type Props = { params: Promise<{ city: string; view: string }> };

async function read(params: Props["params"]) {
  const p = await params;
  const city = cityBySlug(p.city);
  const view = p.view in CITY_VIEWS ? (p.view as CityView) : null;
  return city && view ? { city, view } : null;
}

const DESC: Record<CityView, (c: string) => string> = {
  workshops: (c) => `Hands-on workshops and classes in ${c}: pottery, art, cooking, photography, wellness and more. See dates and prices and book online.`,
  events: (c) => `Local events in ${c}: meetups, board game nights, open mics, house parties and heritage walks. See what's on and book your spot.`,
  "this-weekend": (c) => `Workshops and events in ${c} this Saturday and Sunday. See what's on this weekend and book online.`,
};

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const r = await read(params);
  if (!r) return {};
  return { title: cityHeading(r), description: DESC[r.view](r.city), alternates: { canonical: `/${slugify(r.city)}/${r.view}` } };
}

export default async function Page({ params }: Props) {
  const r = await read(params);
  if (!r) notFound();
  return <CityPage {...r} />;
}
