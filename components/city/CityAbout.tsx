import Link from "next/link";
import { CITY_INFO, CITY_VIEWS, slugify, type CityView } from "@/lib/seo";

/** A short, plain note at the bottom of home and city pages: what Tickkut is in this city, with links to its pages. */
export default function CityAbout({ city }: { city: string }) {
  const info = CITY_INFO[city];
  if (!info) return null;
  const base = `/${slugify(city)}`;
  return (
    <section className="wrap city-about" aria-labelledby="city-about-h">
      <h2 id="city-about-h">Workshops &amp; events in {city}</h2>
      <p>{info.intro}</p>
      <p className="city-about-links">
        <Link href={base}>All in {city}</Link>
        {(Object.keys(CITY_VIEWS) as CityView[]).map((v) => <Link key={v} href={`${base}/${v}`}>{CITY_VIEWS[v].title(city)}</Link>)}
      </p>
    </section>
  );
}
