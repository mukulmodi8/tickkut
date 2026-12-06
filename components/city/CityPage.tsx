import HomePage from "@/components/home/HomePage";
import { CITY_VIEWS, type CityView } from "@/lib/seo";
import type { EventKind } from "@/lib/types";

export interface CityPageProps { city: string; view?: CityView; category?: { name: string; kind: EventKind } }

/** The heading of a city page, used as its title for search engines. */
export function cityHeading({ city, view, category }: CityPageProps) {
  if (category) return category.kind === "workshop" ? `${category.name} workshops in ${city}` : `${category.name} in ${city}`;
  if (view) return CITY_VIEWS[view].title(city);
  return `Workshops & events in ${city}`;
}

/** /jabalpur, /jabalpur/workshops, /jabalpur/events, /jabalpur/this-weekend and category pages: the same design as home. */
export default function CityPage({ city, view, category }: CityPageProps) {
  return (
    <HomePage city={city} kind={category?.kind ?? (view ? CITY_VIEWS[view].kind : undefined)}
      weekend={view === "this-weekend"} category={category?.name} />
  );
}
