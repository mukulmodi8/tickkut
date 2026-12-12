// Reads from Supabase with the public (anon) key. Row-level security in supabase/migrations decides what is visible:
// only published or coming-soon PUBLIC events can be listed; link-only events come back only through event_detail(p_code).
import { createClient, type SupabaseClient } from "@supabase/supabase-js";
import { posterPublicUrl } from "@/lib/poster";
import { SUPABASE_KEY, SUPABASE_URL } from "@/lib/supabase/env";
import type { EventDetail, EventSummary, GuestQuestion, HostSummary, PastEvent, Phase } from "@/lib/types";
import type { DataSource } from "./source";

function db() {
  return createClient(SUPABASE_URL, SUPABASE_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
}

/** one row of the event_cards view */
interface CardRow {
  id: string; code: string; slug: string; title: string; tagline: string; kind: EventSummary["kind"];
  category: string; city: string; area: string; status: EventSummary["status"]; privacy: EventSummary["privacy"];
  poster_url: string | null; colors: string[] | null; from_paise: number | null; next_start: string | null;
  host_slug: string; host_name: string; host_verified: boolean; announce_text: string | null; duration_min: number;
}
/** one row of the host_cards view */
interface HostRow {
  slug: string; name: string; about: string; city: string; verified: boolean;
  rating_avg: number | null; rating_count: number; events_hosted: number; colors: string[] | null; instagram?: string | null;
}

const COLORS: [string, string, string] = ["#9f1239", "#e11d48", "#ffc21a"];

function card(r: CardRow): EventSummary {
  return {
    id: r.id, code: r.code, slug: r.slug, title: r.title, tagline: r.tagline ?? "", kind: r.kind, category: r.category,
    city: r.city, area: r.area ?? "", status: r.status, privacy: r.privacy, posterUrl: posterPublicUrl(r.poster_url ?? ""),
    colors: (r.colors?.length === 3 ? r.colors : COLORS) as [string, string, string],
    fromPaise: r.from_paise ?? 0, nextStart: r.next_start ?? "",
    host: { slug: r.host_slug, name: r.host_name, verified: !!r.host_verified }, durationMin: r.duration_min ?? 120,
    announceText: r.announce_text ?? undefined,
  };
}

function host(r: HostRow): HostSummary {
  return {
    slug: r.slug, name: r.name, about: r.about ?? "", city: r.city, verified: r.verified,
    rating: r.rating_avg != null ? { avg: Number(r.rating_avg), count: r.rating_count } : undefined,
    eventsHosted: r.events_hosted, colors: (r.colors?.length === 2 ? r.colors : ["#e11d48", "#f97316"]) as [string, string],
    instagram: r.instagram || undefined,
  };
}

/** event_detail() returns { card, host, about, ..., sessions[], tiers[] } as JSON */
interface DetailJson {
  card: CardRow; host: HostRow; about: string; duration_min: number; language: string; age_limit: string;
  learn: string[]; included: string[]; venue_name: string; venue_is_private: boolean; max_per_booking: number; guest_questions: GuestQuestion[] | null;
  ticket_mode?: "types" | "phases"; booking_opens_at?: string | null;
  sessions: { id: string; starts_at: string; capacity: number; left: number; sales_end?: string;
    phases?: { tier_id: string; state: Phase["state"]; left: number; quantity: number; ends_at: string | null }[] | null }[];
  tiers: { id: string; name: string; price_paise: number; note: string | null }[];
}

function detail(j: DetailJson): EventDetail {
  return {
    ...card(j.card), about: j.about ?? "", language: j.language ?? "", ageLimit: j.age_limit ?? "",
    learn: j.learn ?? [], included: j.included ?? [], venueName: j.venue_name ?? "", venueIsPrivate: j.venue_is_private,
    maxPerBooking: j.max_per_booking, guestQuestions: j.guest_questions ?? [],
    ticketMode: j.ticket_mode === "phases" ? "phases" : "types", bookingOpensAt: j.booking_opens_at ?? undefined,
    sessions: (j.sessions ?? []).map((s) => ({ id: s.id, startsAt: s.starts_at, capacity: s.capacity, left: s.left, salesEnd: s.sales_end,
      phases: s.phases?.map((p) => ({ tierId: p.tier_id, state: p.state, left: p.left, quantity: p.quantity, endsAt: p.ends_at })) })),
    tiers: (j.tiers ?? []).map((t) => ({ id: t.id, name: t.name, pricePaise: t.price_paise, note: t.note ?? undefined })),
    hostDetail: host(j.host),
  };
}

/** event_detail() with the given client (default: anonymous). Signed in as the owner, it also returns published events
 *  of hosts that are not approved yet, so the owner can check them (see eventPreview). */
export async function eventDetail(args: { p_slug?: string; p_code?: string }, sb: SupabaseClient = db()) {
  const { data, error } = await sb.rpc("event_detail", args);
  if (error) throw new Error(`event_detail failed: ${error.message}`);
  return data ? detail(data as DetailJson) : null;
}

/** Any event of the signed-in host (draft included) as guests would see it; null for anyone else (event_preview()). */
export async function eventPreviewById(sb: SupabaseClient, id: string) {
  const { data, error } = await sb.rpc("event_preview", { p_event: id });
  if (error) throw new Error(`event_preview failed: ${error.message}`);
  return data ? detail(data as DetailJson) : null;
}

export const supabaseSource: DataSource = {
  kind: "supabase",
  async listEvents(city) {
    const { data, error } = await db().from("event_cards").select("*").eq("city", city)
      .order("next_start", { ascending: true, nullsFirst: false });
    if (error) throw new Error(`event_cards failed: ${error.message}`);
    return (data as CardRow[]).map(card);
  },
  eventBySlug: (slug) => eventDetail({ p_slug: slug }),
  eventByCode: (code) => eventDetail({ p_code: code }),
  async pastEventBySlug(slug) {
    const { data, error } = await db().rpc("past_event", { p_slug: slug });
    if (error || !data) return null; // before the SEO migration runs, ended events simply show "not found"
    const j = data as Record<string, string>;
    return {
      slug: j.slug!, title: j.title!, tagline: j.tagline ?? "", kind: j.kind as PastEvent["kind"], category: j.category!, city: j.city!,
      area: j.area ?? "", status: j.status as PastEvent["status"], host: { slug: j.host_slug!, name: j.host_name! }, lastStart: j.last_start ?? "",
    };
  },
  hostPage: (slug) => loadHostPage(db(), slug),
};

/** A host page read with the given client. Signed in as the host or the owner, row-level security also returns a host
 *  that is not approved yet (see hostPagePreview). */
export async function loadHostPage(sb: SupabaseClient, slug: string) {
  const { data: h, error } = await sb.from("host_cards").select("*").eq("slug", slug).maybeSingle();
  if (error) throw new Error(`host_cards failed: ${error.message}`);
  if (!h) return null;
  const { data: evs, error: e2 } = await sb.from("event_cards").select("*").eq("host_slug", slug)
    .order("next_start", { ascending: true, nullsFirst: false });
  if (e2) throw new Error(`event_cards failed: ${e2.message}`);
  return { host: host(h as HostRow), events: (evs as CardRow[]).map(card) };
}
