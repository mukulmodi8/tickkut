// Host tools: read the signed-in host's events, one event for the editor, and the guest list.
// Everything goes through database functions that only ever return the host's own events.
import { redirect } from "next/navigation";
import { currentUser, type Me } from "@/lib/auth";
import { supabaseConfigured } from "@/lib/data";
import { supabaseServer } from "@/lib/supabase/server";
import type { EventKind, EventStatus, GuestQuestion, Privacy } from "@/lib/types";

export interface HostEventRow {
  id: string; code: string; slug: string; title: string; status: EventStatus; privacy: Privacy; kind: EventKind;
  category: string; colors: [string, string, string]; announceText: string | null;
  nextStart: string | null; lastStart: string | null; dates: number;
  capacity: number; sold: number; soldTotal: number; checkedIn: number; ticketPaise: number; interest: number;
}

export interface EditorSession { id?: string; startsAt: string; capacity: number; cancelled?: boolean; sold?: number; booked?: boolean }
/** quantity and endsAt are used only when the event sells in phases (ticketMode "phases"): the phase's tickets and,
 *  optionally, when it ends (the last phase has no end time). */
export interface EditorTier { id?: string; name: string; pricePaise: number; note: string; booked?: boolean; quantity?: number; endsAt?: string }

/** What the event editor works on. New events start from emptyEvent(). */
export interface EditorEvent {
  id?: string; code?: string; slug?: string;
  title: string; tagline: string; about: string; kind: EventKind; category: string;
  area: string; venueName: string; venueIsPrivate: boolean; fullAddress: string; directions: string; mapLink: string;
  colors: [string, string, string]; durationMin: number; language: string; ageLimit: string;
  learn: string[]; included: string[]; status: EventStatus; privacy: Privacy; maxPerBooking: number;
  guestQuestions: GuestQuestion[]; announceText: string; hasInviteCode: boolean;
  /** online booking stays open this many minutes after a date starts (0, 15, 30 or 60), for guests at the door */
  lateBookingMin: number;
  /** when guests can start booking (ISO); empty = as soon as it is on sale */
  bookingOpensAt: string;
  /** "types": ticket types on sale side by side; "phases": one ticket sold in price phases (20270105000000_ticket_phases.sql) */
  ticketMode: "types" | "phases";
  /** phase mode: tickets left when a phase ends by time move to the next phase */
  phaseRollover: boolean;
  /** uploaded poster (a path in the "posters" bucket), empty when the drawn poster is used */
  posterPath?: string;
  sessions: EditorSession[]; tiers: EditorTier[];
}

export interface Guest {
  id: string; sessionId: string; startsAt: string; entryCode: string; name: string; phone: string | null; email: string | null;
  qty: number; items: string; answers: Record<string, string | boolean>; checkedIn: number; checkedInAt: string | null; bookedAt: string;
  /** answer to "Have you ever attended <host>'s event before?"; null on older bookings */
  beenBefore: boolean | null;
}

export function emptyEvent(): EditorEvent {
  return {
    title: "", tagline: "", about: "", kind: "workshop", category: "", area: "", venueName: "", venueIsPrivate: false,
    fullAddress: "", directions: "", mapLink: "", colors: ["#9f1239", "#e11d48", "#ffc21a"], durationMin: 120, language: "", ageLimit: "",
    learn: [], included: [], status: "draft", privacy: "public", maxPerBooking: 6, guestQuestions: [], announceText: "",
    hasInviteCode: false, lateBookingMin: 0, bookingOpensAt: "", ticketMode: "types", phaseRollover: true, sessions: [], tiers: [{ name: "Entry", pricePaise: 0, note: "" }],
  };
}

/** For host pages: the signed-in host, or a redirect to sign in / become a host. */
export async function requireHost(next: string): Promise<Me & { host: NonNullable<Me["host"]> }> {
  if (!supabaseConfigured()) redirect("/for-hosts");
  const me = await currentUser();
  if (!me) redirect(`/signin?as=host-login&next=${encodeURIComponent(next)}`);
  if (!me.host) redirect("/host/apply");
  return me as Me & { host: NonNullable<Me["host"]> };
}

/** Whether Tickkut can reach this host: a saved contact phone, or the SMS-verified sign-in phone.
 *  Events go on sale only when this is true (20261229000000_profile_edit.sql). */
export async function hostHasPhone(me: Me): Promise<boolean> {
  if (me.phoneVerified) return true;
  const supabase = await supabaseServer();
  const { data: host } = await supabase.from("hosts").select("id").eq("profile_id", me.id).maybeSingle();
  if (!host) return false;
  const { data } = await supabase.from("host_contacts").select("host_id").eq("host_id", host.id).maybeSingle();
  return Boolean(data);
}

/* eslint-disable @typescript-eslint/no-explicit-any */
export async function hostEvents(): Promise<HostEventRow[]> {
  const { data, error } = await (await supabaseServer()).rpc("host_events");
  if (error || !Array.isArray(data)) return [];
  return data.map((r: any) => ({
    id: r.id, code: r.code, slug: r.slug, title: r.title, status: r.status, privacy: r.privacy, kind: r.kind, category: r.category,
    colors: r.colors, announceText: r.announce_text, nextStart: r.next_start, lastStart: r.last_start, dates: r.dates,
    capacity: r.capacity, sold: r.sold, soldTotal: r.sold_total, checkedIn: r.checked_in, ticketPaise: r.ticket_paise, interest: r.interest,
  }));
}

export async function hostEvent(id: string): Promise<EditorEvent | null> {
  if (!/^[0-9a-f-]{36}$/i.test(id)) return null;
  const supabase = await supabaseServer();
  const { data: r, error } = await supabase.rpc("host_event", { p_event: id }) as { data: any; error: unknown };
  if (error || !r) return null;
  // phase settings are read from the tables (row-level security shows a host their own event)
  const [{ data: e }, { data: ph }, { data: sec }] = await Promise.all([
    supabase.from("events").select("ticket_mode, phase_rollover, poster_path, booking_opens_at").eq("id", id).maybeSingle(),
    supabase.from("tiers").select("id, quantity, ends_at").eq("event_id", id),
    supabase.from("event_secrets").select("directions").eq("event_id", id).maybeSingle(),
  ]);
  const phase = new Map((ph ?? []).map((t: any) => [t.id as string, t]));
  return {
    id: r.id, code: r.code, slug: r.slug, title: r.title, tagline: r.tagline, about: r.about, kind: r.kind, category: r.category,
    area: r.area, venueName: r.venue_name, venueIsPrivate: r.venue_is_private, fullAddress: r.full_address, directions: sec?.directions ?? "", mapLink: r.map_link,
    colors: r.colors, durationMin: r.duration_min, language: r.language, ageLimit: r.age_limit, learn: r.learn, included: r.included,
    status: r.status, privacy: r.privacy, maxPerBooking: r.max_per_booking, guestQuestions: r.guest_questions ?? [],
    announceText: r.announce_text ?? "", hasInviteCode: r.has_invite_code, lateBookingMin: r.late_booking_min ?? 0, bookingOpensAt: e?.booking_opens_at ?? "",
    ticketMode: e?.ticket_mode === "phases" ? "phases" : "types", phaseRollover: e?.phase_rollover ?? true, posterPath: e?.poster_path ?? "",
    sessions: (r.sessions ?? []).map((s: any) => ({ id: s.id, startsAt: s.starts_at, capacity: s.capacity, cancelled: s.cancelled, sold: s.sold, booked: s.booked })),
    tiers: (r.tiers ?? []).map((t: any) => ({ id: t.id, name: t.name, pricePaise: t.price_paise, note: t.note ?? "", booked: t.booked,
      quantity: phase.get(t.id)?.quantity ?? undefined, endsAt: phase.get(t.id)?.ends_at ?? undefined })),
  };
}

/** The guest list of a link-only event (who may book), for the host's editor. */
export async function guestInvites(id: string): Promise<{ on: boolean; entries: string[] }> {
  const { data } = await (await supabaseServer()).rpc("host_guest_invites", { p_event: id });
  const r = data as { on?: boolean; entries?: string[] } | null;
  return { on: Boolean(r?.on), entries: r?.entries ?? [] };
}

export async function guestList(id: string): Promise<{ questions: GuestQuestion[]; guests: Guest[] } | null> {
  if (!/^[0-9a-f-]{36}$/i.test(id)) return null;
  const { data: r, error } = await (await supabaseServer()).rpc("host_guest_list", { p_event: id }) as { data: any; error: unknown };
  if (error || !r) return null;
  return {
    questions: r.questions ?? [],
    guests: (r.guests ?? []).map((g: any) => ({
      id: g.id, sessionId: g.session_id, startsAt: g.starts_at, entryCode: g.entry_code, name: g.name, phone: g.phone, email: g.email,
      qty: g.qty, items: g.items ?? "", answers: g.answers ?? {}, checkedIn: g.checked_in, checkedInAt: g.checked_in_at, bookedAt: g.booked_at, beenBefore: g.been_before ?? null,
    })),
  };
}
/* eslint-enable @typescript-eslint/no-explicit-any */

export async function categories(): Promise<{ name: string; kind: EventKind; icon: string }[]> {
  const { data } = await (await supabaseServer()).from("categories").select("name, kind, icon").order("sort");
  return (data ?? []) as { name: string; kind: EventKind; icon: string }[];
}

export const STATUS_LABEL: Record<EventStatus, string> = {
  draft: "Draft", coming_soon: "Coming soon", published: "On sale", cancelled: "Cancelled", ended: "Ended",
};

