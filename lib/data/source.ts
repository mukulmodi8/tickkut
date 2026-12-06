import type { EventDetail, EventSummary, HostPage, PastEvent } from "@/lib/types";

/** Everything the public pages need to read. Two implementations: Supabase (real) and the local seed (development only). */
export interface DataSource {
  readonly kind: "supabase" | "seed" | "none";
  /** published and coming-soon public events in a city */
  listEvents(city: string): Promise<EventSummary[]>;
  /** a public event by its readable slug (link-only events are not found this way) */
  eventBySlug(slug: string): Promise<EventDetail | null>;
  /** a public event that is over (ended, cancelled or no dates left), for its "this event has ended" page */
  pastEventBySlug(slug: string): Promise<PastEvent | null>;
  /** any published or coming-soon event by its short link code, including link-only ones */
  eventByCode(code: string): Promise<EventDetail | null>;
  /** a host's public page with their public upcoming events */
  hostPage(slug: string): Promise<HostPage | null>;
}

/** Used in a production build that has no Supabase keys yet: the site shows empty states, never sample events. */
export const emptySource: DataSource = {
  kind: "none",
  listEvents: async () => [],
  eventBySlug: async () => null,
  pastEventBySlug: async () => null,
  eventByCode: async () => null,
  hostPage: async () => null,
};
