import type { Metadata } from "next";
import { notFound } from "next/navigation";
import CityPage, { cityHeading } from "@/components/city/CityPage";
import { listEvents } from "@/lib/data";
import { CATEGORY_MIN_EVENTS, CITY_VIEWS, cityBySlug, dated, slugify } from "@/lib/seo";

// /jabalpur/workshops/art-craft. Only categories with CATEGORY_MIN_EVENTS upcoming events are indexed and linked;
// thinner ones still open (old links keep working) but tell search engines not to list them.
type Props = { params: Promise<{ city: string; view: string; category: string }> };

async function read(params: Props["params"]) {
  const p = await params;
  const city = cityBySlug(p.city);
  if (!city || (p.view !== "workshops" && p.view !== "events")) return null;
  const kind = CITY_VIEWS[p.view].kind;
  const all = await listEvents(city);
  const name = all.find((e) => e.kind === kind && slugify(e.category) === p.category)?.category;
  if (!name) return null;
  const count = dated(all).filter((e) => e.kind === kind && e.category === name).length;
  return { city, view: p.view as "workshops" | "events", category: { name, kind }, count };
}

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const r = await read(params);
  if (!r) return {};
  return {
    title: cityHeading(r),
    description: `${cityHeading(r)}: upcoming dates, prices and hosts. Book your spot on Tickkut.`,
    alternates: { canonical: `/${slugify(r.city)}/${r.view}/${slugify(r.category.name)}` },
    robots: r.count >= CATEGORY_MIN_EVENTS ? undefined : { index: false, follow: true },
  };
}

export default async function Page({ params }: Props) {
  const r = await read(params);
  if (!r) notFound();
  return <CityPage city={r.city} view={r.view} category={r.category} />;
}
