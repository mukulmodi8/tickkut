import type { Metadata } from "next";
import { notFound } from "next/navigation";
import CityPage, { cityHeading } from "@/components/city/CityPage";
import { CITY_INFO, cityBySlug, slugify, stateOf } from "@/lib/seo";

type Props = { params: Promise<{ city: string }> };

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const city = cityBySlug((await params).city);
  if (!city) return {};
  return {
    title: cityHeading({ city }),
    description: `Book workshops, classes and local events in ${city}${stateOf(city) ? `, ${stateOf(city)}` : ""}: art, cooking, photography, music, meetups and heritage walks run by local hosts.`,
    alternates: { canonical: `/${slugify(city)}` },
  };
}

export default async function Page({ params }: Props) {
  const city = cityBySlug((await params).city);
  if (!city || !CITY_INFO[city]) notFound();
  return <CityPage city={city} />;
}
