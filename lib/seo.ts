// Search-engine helpers: city and category addresses, the city text, and the structured data (JSON-LD) Google reads.
import { dayKey } from "./format";
import { SITE } from "./site";
import type { EventDetail, EventKind, EventSummary } from "./types";

/** "Jabalpur" -> "jabalpur" (used in /jabalpur/...) */
export const slugify = (s: string) => s.toLowerCase().replace(/&/g, " ").replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");

export function cityBySlug(slug: string) {
  return (SITE.liveCities as readonly string[]).find((c) => slugify(c) === slug) ?? null;
}

/** The city sub-pages. "events" means local events (kind "event"), as on the site. */
export const CITY_VIEWS = {
  workshops: { kind: "workshop" as EventKind, title: (c: string) => `Workshops in ${c}` },
  events: { kind: "event" as EventKind, title: (c: string) => `Local events in ${c}` },
  "this-weekend": { kind: undefined, title: (c: string) => `Things to do in ${c} this weekend` },
} as const;
export type CityView = keyof typeof CITY_VIEWS;

/** A category gets its own indexable page only with this many upcoming dated events. */
export const CATEGORY_MIN_EVENTS = 3;

/** Short, honest text for each city page. Add one when a city goes live. */
export const CITY_INFO: Record<string, { state: string; intro: string }> = {
  Jabalpur: {
    state: "Madhya Pradesh",
    intro:
      "Tickkut lists workshops and local events in Jabalpur as local hosts add them: pottery and art classes, cooking " +
      "sessions, photography walks, board game nights, open mics and heritage walks, across Napier Town, Civil Lines, " +
      "Wright Town, Vijay Nagar and the rest of the city. Every listing comes from the person running it, and you book " +
      "your spot online and show your entry code at the door.",
  },
};

export const stateOf = (city: string) => CITY_INFO[city]?.state ?? "";

/** "Napier Town, Jabalpur" (or just the city when there is no area) */
export const placeOf = (e: { area: string; city: string }) => [e.area, e.city].filter(Boolean).join(", ");

/** upcoming, dated events (the ones that can be booked) */
export const dated = (events: EventSummary[]) =>
  events.filter((e) => e.status === "published" && e.nextStart).sort((a, b) => a.nextStart.localeCompare(b.nextStart));

/** true if the moment falls on the coming Saturday or Sunday, India time (today counts if it is one) */
export function isThisWeekend(iso: string, now = new Date()) {
  const wd = new Date(now.toLocaleString("en-US", { timeZone: "Asia/Kolkata" })).getDay();
  const toSat = wd === 0 ? -1 : 6 - wd;
  const day = (n: number) => dayKey(new Date(now.getTime() + n * 864e5));
  const d = dayKey(iso);
  return d === day(toSat) || d === day(toSat + 1);
}

/** categories of a city's upcoming events with at least CATEGORY_MIN_EVENTS, by kind */
export function strongCategories(events: EventSummary[], kind?: EventKind) {
  const n = new Map<string, { name: string; kind: EventKind; count: number }>();
  for (const e of dated(events)) {
    if (kind && e.kind !== kind) continue;
    const k = `${e.kind}:${e.category}`;
    n.set(k, { name: e.category, kind: e.kind, count: (n.get(k)?.count ?? 0) + 1 });
  }
  return [...n.values()].filter((c) => c.count >= CATEGORY_MIN_EVENTS);
}

export const viewOfKind = (kind: EventKind): CityView => (kind === "workshop" ? "workshops" : "events");

/* ---------- structured data ---------- */

/** Safe to put inside <script type="application/ld+json"> */
export const ldJson = (data: unknown) => JSON.stringify(data).replace(/</g, "\\u003c");

const abs = (p: string) => new URL(p, SITE.url).toString();

export function organizationLd() {
  return [
    { "@context": "https://schema.org", "@type": "Organization", "@id": abs("/#org"), name: SITE.name, url: abs("/"), logo: abs("/apple-icon.png") },
    { "@context": "https://schema.org", "@type": "WebSite", "@id": abs("/#site"), name: SITE.name, url: abs("/"), inLanguage: "en-IN", publisher: { "@id": abs("/#org") } },
  ];
}

/** One schema.org Event per upcoming date of a public event. Private venues show only the area. */
export function eventLd(e: EventDetail) {
  if (e.privacy !== "public" || e.status !== "published") return [];
  const url = abs(`/events/${e.slug}`);
  const place = e.venueIsPrivate || !e.venueName ? e.area
    : !e.area || e.venueName.toLowerCase().includes(e.area.toLowerCase()) ? e.venueName : `${e.venueName}, ${e.area}`;
  const location = {
    "@type": "Place",
    name: place || e.city,
    address: { "@type": "PostalAddress", ...(e.area ? { streetAddress: e.area } : {}), addressLocality: e.city, addressRegion: stateOf(e.city) || undefined, addressCountry: "IN" },
  };
  return e.sessions.slice(0, 10).map((s) => ({
    "@context": "https://schema.org",
    "@type": "Event",
    name: e.title,
    description: e.tagline || e.about.slice(0, 300),
    url,
    image: [e.posterUrl || abs(`/events/${e.slug}/opengraph-image`)],
    startDate: istIso(s.startsAt),
    endDate: istIso(new Date(new Date(s.startsAt).getTime() + e.durationMin * 60e3).toISOString()),
    eventStatus: "https://schema.org/EventScheduled",
    eventAttendanceMode: "https://schema.org/OfflineEventAttendanceMode",
    inLanguage: e.language || undefined,
    location,
    organizer: { "@type": "Organization", name: e.hostDetail.name, url: abs(`/h/${e.hostDetail.slug}`) },
    offers: e.tiers.map((t) => ({
      "@type": "Offer",
      name: t.name,
      price: (t.pricePaise / 100).toFixed(2),
      priceCurrency: "INR",
      availability: s.left > 0 ? "https://schema.org/InStock" : "https://schema.org/SoldOut",
      validFrom: e.bookingOpensAt ? istIso(e.bookingOpensAt) : undefined,
      url,
    })),
  }));
}

/** ISO time written in India time with its offset, e.g. 2026-12-12T18:30:00+05:30 */
export function istIso(iso: string) {
  const d = new Date(new Date(iso).getTime() + 330 * 60e3);
  return d.toISOString().slice(0, 19) + "+05:30";
}
