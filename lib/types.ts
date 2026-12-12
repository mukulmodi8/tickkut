// Shapes the pages work with. The database (supabase/migrations) stores the same things;
// lib/data turns rows into these.

export type EventKind = "workshop" | "event";
export type EventStatus = "draft" | "coming_soon" | "published" | "cancelled" | "ended";
/** public: listed everywhere. link_only: only via its /e/ link (optional invite code). approval: guests request to join. */
export type Privacy = "public" | "link_only" | "approval";

export interface Tier {
  id: string;
  name: string;
  /** price in paise (₹1 = 100 paise); 0 = free */
  pricePaise: number;
  note?: string;
}

export interface Session {
  id: string;
  /** ISO date-time with offset, e.g. 2026-12-12T18:30:00+05:30 */
  startsAt: string;
  capacity: number;
  /** spots still free (capacity minus confirmed bookings and live holds) */
  left: number;
  /** when online booking closes: the start, or later if the host keeps it open for latecomers */
  salesEnd?: string;
  /** only when the event sells in phases: every phase of this date, in order */
  phases?: Phase[];
}

export interface HostSummary {
  slug: string;
  name: string;
  about: string;
  city: string;
  verified: boolean;
  /** shown only once the host has enough ratings (see SITE.ratingMinShow) */
  rating?: { avg: number; count: number };
  eventsHosted: number;
  /** two colours for the avatar circle */
  colors: [string, string];
  /** Instagram username (no @), if the host added one */
  instagram?: string;
}

export interface EventSummary {
  id: string;
  /** short random code for the shareable /e/<code> link */
  code: string;
  slug: string;
  title: string;
  tagline: string;
  kind: EventKind;
  category: string;
  city: string;
  area: string;
  status: EventStatus;
  privacy: Privacy;
  /** poster image URL, or empty to draw generated cover art */
  posterUrl: string;
  /** three colours for generated cover art */
  colors: [string, string, string];
  fromPaise: number;
  /** first upcoming session start (ISO), empty for coming-soon events */
  nextStart: string;
  host: { slug: string; name: string; verified: boolean };
  durationMin: number;
  /** coming soon only: e.g. "Date announced mid-January" */
  announceText?: string;
}

/** A question the host chose to ask guests when they book. Optional: most events have none. */
export interface GuestQuestion {
  id: string;
  label: string;
  /** "text" = short answer, "long" = paragraph (up to 1000 characters), "choice" = pick one, "multi" = tick any,
   *  "agree" = a rule the guest must tick (always required; up to 3, not counted in the 8 questions) */
  kind: "yes_no" | "text" | "long" | "number" | "choice" | "multi" | "agree";
  required: boolean;
  /** only for "choice" and "multi" */
  choices?: string[];
  /** only for "choice" and "multi": adds "Other" with a short text box */
  other?: boolean;
  /** only for "text": the most characters (10 to 200, default 80) */
  max?: number;
}

/** One price phase of a date (event sold in phases). left: tickets still for sale in it (for an upcoming phase, its own
 *  tickets; unsold ones from earlier phases may still be added). endsAt: when it ends, if the host set a time. */
export interface Phase {
  tierId: string;
  state: "ended" | "sold_out" | "on_sale" | "upcoming";
  left: number;
  quantity: number;
  endsAt: string | null;
}

export interface EventDetail extends EventSummary {
  about: string;
  language: string;
  ageLimit: string;
  learn: string[];
  included: string[];
  venueName: string;
  /** true for homes and private venues: the full address shows only on confirmed tickets */
  venueIsPrivate: boolean;
  /** most tickets one booking may hold */
  maxPerBooking: number;
  /** empty unless the host turned on "Ask guests a few questions" */
  guestQuestions: GuestQuestion[];
  /** "phases": one ticket sold in price phases (sessions[].phases); otherwise ticket types side by side */
  ticketMode?: "types" | "phases";
  /** guests can book from this moment on; missing = as soon as it is on sale */
  bookingOpensAt?: string;
  sessions: Session[];
  tiers: Tier[];
  hostDetail: HostSummary;
}

export interface HostPage {
  host: HostSummary;
  events: EventSummary[];
}

/** What a link-only event's booking box asks for: the invite code, a guest-list account, or nothing. */
export type EventAccess = "open" | "code" | "guest_list";

/** What an event page shows after the event is over (no address, no booking). */
export interface PastEvent {
  slug: string; title: string; tagline: string; kind: EventKind; category: string; city: string; area: string;
  status: EventStatus; host: { slug: string; name: string }; lastStart: string;
}
