// The signed-in guest's bookings, read through the my_bookings() database function (it only ever returns your own).
import { supabaseServer } from "@/lib/supabase/server";

/** refund_due: paid, but the seats were gone when the payment arrived (the owner refunds it) */
export type BookingState = "confirmed" | "awaiting_payment" | "expired" | "cancelled" | "refunded" | "refund_due";

export interface MyBooking {
  id: string;
  entryCode: string | null;
  state: BookingState;
  holdExpiresAt: string | null;
  ticketPaise: number;
  feePaise: number;
  totalPaise: number;
  startsAt: string;
  durationMin: number;
  sessionCancelled: boolean;
  items: { name: string; qty: number; unitPaise: number }[];
  event: {
    id: string; title: string; slug: string; code: string; privacy: string; kind: string; colors: string[];
    area: string; city: string; hostName: string; venue: string; address: string | null; directions: string | null;
  };
  /** the page that shows this event (public slug, or the private short link) */
  eventPath: string;
  /** checked in at the door, and the date started less than SITE.ratingDays ago */
  canRate: boolean;
  /** the guest's own rating, once given */
  rating: MyRating | null;
}

export interface MyRating { stars: number; tags: string[]; review: string; hostReply: string | null }

interface Row {
  id: string; entry_code: string | null; state: BookingState; hold_expires_at: string | null;
  ticket_paise: number; fee_paise: number; total_paise: number; starts_at: string; duration_min: number; session_cancelled: boolean;
  can_rate?: boolean; rating?: { stars: number; tags: string[] | null; review: string; host_reply: string | null } | null;
  items: { name: string; qty: number; unit_paise: number }[] | null;
  event: { id: string; title: string; slug: string; code: string; privacy: string; kind: string; colors: string[] | null;
    area: string; city: string; host_name: string; venue: string | null; address: string | null; directions?: string | null };
}

function toBooking(r: Row): MyBooking {
  return {
    id: r.id, entryCode: r.entry_code, state: r.state, holdExpiresAt: r.hold_expires_at,
    ticketPaise: r.ticket_paise, feePaise: r.fee_paise, totalPaise: r.total_paise,
    startsAt: r.starts_at, durationMin: r.duration_min, sessionCancelled: r.session_cancelled,
    items: (r.items ?? []).map((i) => ({ name: i.name, qty: i.qty, unitPaise: i.unit_paise })),
    event: {
      id: r.event.id, title: r.event.title, slug: r.event.slug, code: r.event.code, privacy: r.event.privacy, kind: r.event.kind,
      colors: r.event.colors ?? ["#7a1730", "#e0294f", "#ffc21a"], area: r.event.area, city: r.event.city,
      hostName: r.event.host_name, venue: r.event.venue ?? r.event.area, address: r.event.address || null, directions: r.event.directions || null,
    },
    eventPath: r.event.privacy === "public" ? `/events/${r.event.slug}` : `/e/${r.event.code}`,
    canRate: Boolean(r.can_rate),
    rating: r.rating ? { stars: r.rating.stars, tags: r.rating.tags ?? [], review: r.rating.review ?? "", hostReply: r.rating.host_reply } : null,
  };
}

export async function myBookings(): Promise<MyBooking[]> {
  const { data, error } = await (await supabaseServer()).rpc("my_bookings");
  if (error || !Array.isArray(data)) return [];
  return (data as Row[]).map(toBooking);
}

export async function myBooking(id: string): Promise<MyBooking | null> {
  if (!/^[0-9a-f-]{36}$/i.test(id)) return null;
  const { data, error } = await (await supabaseServer()).rpc("my_bookings", { p_booking: id });
  if (error || !Array.isArray(data) || !data.length) return null;
  return toBooking(data[0] as Row);
}
