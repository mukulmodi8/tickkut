// DEVELOPMENT ONLY. Reads scripts/seed/seed.json from disk so you can see the pages before Supabase exists.
// lib/data/index.ts only loads this file when NODE_ENV is "development" and no Supabase keys are set.
import { readFile } from "node:fs/promises";
import path from "node:path";
import type { EventDetail, EventSummary, GuestQuestion, HostSummary, PastEvent } from "@/lib/types";
import type { DataSource } from "./source";

interface SeedSession { day: number; time: string; capacity: number; sold: number }
interface SeedTier { id: string; name: string; price: number; note?: string }
interface SeedEvent {
  id: string; code: string; slug: string; host: string; title: string; tagline: string;
  kind: EventDetail["kind"]; category: string; area: string; status: EventDetail["status"]; privacy: EventDetail["privacy"];
  colors: [string, string, string]; durationMin: number; language: string; ageLimit: string;
  venueName: string; venueIsPrivate: boolean; maxPerBooking: number; announceText?: string; guestQuestions?: GuestQuestion[];
  about: string; learn: string[]; included: string[]; tiers: SeedTier[]; sessions: SeedSession[];
}
interface SeedHost extends Omit<HostSummary, "rating"> { rating?: { avg: number; count: number } }
interface Seed { hosts: SeedHost[]; events: SeedEvent[] }

async function load(): Promise<Seed> {
  const file = path.join(process.cwd(), "scripts", "seed", "seed.json");
  return JSON.parse(await readFile(file, "utf8")) as Seed;
}

/** "day from today" + "HH:MM" India time -> ISO string */
function startIso(day: number, hhmm: string) {
  const today = new Date().toLocaleDateString("en-CA", { timeZone: "Asia/Kolkata" });
  const base = new Date(`${today}T${hhmm}:00+05:30`);
  return new Date(base.getTime() + day * 864e5).toISOString();
}

function toDetail(e: SeedEvent, hosts: SeedHost[]): EventDetail {
  const h = hosts.find((x) => x.slug === e.host)!;
  const sessions = e.sessions
    .map((s, i) => ({ id: `${e.id}-s${i}`, startsAt: startIso(s.day, s.time), capacity: s.capacity, left: Math.max(0, s.capacity - s.sold) }))
    .filter((s) => new Date(s.startsAt).getTime() > Date.now());
  const tiers = e.tiers.map((t) => ({ id: t.id, name: t.name, pricePaise: t.price * 100, note: t.note }));
  return {
    id: e.id, code: e.code, slug: e.slug, title: e.title, tagline: e.tagline, kind: e.kind, category: e.category,
    city: h.city, area: e.area, status: e.status, privacy: e.privacy, posterUrl: "", colors: e.colors,
    fromPaise: Math.min(...tiers.map((t) => t.pricePaise)),
    nextStart: sessions[0]?.startsAt ?? "",
    host: { slug: h.slug, name: h.name, verified: h.verified }, announceText: e.announceText,
    about: e.about, durationMin: e.durationMin, language: e.language, ageLimit: e.ageLimit,
    learn: e.learn, included: e.included, venueName: e.venueName, venueIsPrivate: e.venueIsPrivate,
    maxPerBooking: e.maxPerBooking, guestQuestions: e.guestQuestions ?? [], sessions, tiers,
    hostDetail: { ...h, rating: h.rating && h.rating.count >= 3 ? h.rating : undefined },
  };
}

const summary = ({ id, code, slug, title, tagline, kind, category, city, area, status, privacy, posterUrl, colors, fromPaise, nextStart, host, announceText, durationMin }: EventDetail): EventSummary =>
  ({ id, code, slug, title, tagline, kind, category, city, area, status, privacy, posterUrl, colors, fromPaise, nextStart, host, announceText, durationMin });

const visible = (e: EventDetail) => e.status === "coming_soon" || (e.status === "published" && e.sessions.length > 0);

export const seedSource: DataSource = {
  kind: "seed",
  async listEvents(city) {
    const s = await load();
    return s.events.map((e) => toDetail(e, s.hosts))
      .filter((e) => e.city === city && e.privacy === "public" && visible(e))
      .map(summary);
  },
  async eventBySlug(slug) {
    const s = await load();
    const e = s.events.find((x) => x.slug === slug);
    const d = e && toDetail(e, s.hosts);
    return d && d.privacy === "public" && visible(d) ? d : null;
  },
  async pastEventBySlug(slug): Promise<PastEvent | null> {
    const s = await load();
    const e = s.events.find((x) => x.slug === slug);
    const d = e && toDetail(e, s.hosts);
    if (!e || !d || d.privacy !== "public" || visible(d) || e.status === "draft") return null;
    const last = e.sessions.map((x) => startIso(x.day, x.time)).sort().at(-1) ?? "";
    return { slug: d.slug, title: d.title, tagline: d.tagline, kind: d.kind, category: d.category, city: d.city, area: d.area,
      status: d.status, host: { slug: d.host.slug, name: d.host.name }, lastStart: last };
  },
  async eventByCode(code) {
    const s = await load();
    const e = s.events.find((x) => x.code === code);
    const d = e && toDetail(e, s.hosts);
    return d && visible(d) ? d : null;
  },
  async hostPage(slug) {
    const s = await load();
    const h = s.hosts.find((x) => x.slug === slug);
    if (!h) return null;
    const events = s.events.filter((e) => e.host === slug).map((e) => toDetail(e, s.hosts))
      .filter((e) => e.privacy === "public" && visible(e));
    return { host: { ...h, rating: h.rating && h.rating.count >= 3 ? h.rating : undefined }, events: events.map(summary) };
  },
};
