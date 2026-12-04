// Small helpers for showing prices and dates the Indian way. All times are shown in India time.

const TZ = "Asia/Kolkata";

export function inr(paise: number) {
  if (paise === 0) return "Free";
  const r = paise / 100;
  return "₹" + r.toLocaleString("en-IN", { maximumFractionDigits: r % 1 ? 2 : 0 });
}

export function fromPrice(paise: number) {
  return paise === 0 ? "Free" : `From ${inr(paise)}`;
}

/** yyyy-mm-dd of a moment, in India time */
export function dayKey(iso: string | Date) {
  const d = typeof iso === "string" ? new Date(iso) : iso;
  return d.toLocaleDateString("en-CA", { timeZone: TZ });
}

export function shortDate(iso: string) {
  return new Date(iso).toLocaleDateString("en-IN", { timeZone: TZ, weekday: "short", day: "numeric", month: "short" });
}

export function longDate(iso: string) {
  return new Date(iso).toLocaleDateString("en-IN", { timeZone: TZ, weekday: "long", day: "numeric", month: "long" });
}

export function time(iso: string) {
  return new Date(iso).toLocaleTimeString("en-IN", { timeZone: TZ, hour: "numeric", minute: "2-digit", hour12: true }).toUpperCase();
}

/** "Today", "Tomorrow" or "Sat, 12 Dec" */
export function relDay(iso: string, now = new Date()) {
  const k = dayKey(iso), today = dayKey(now);
  const tomorrow = dayKey(new Date(now.getTime() + 864e5));
  return k === today ? "Today" : k === tomorrow ? "Tomorrow" : shortDate(iso);
}

/** "Date announced mid-January" -> "mid-January" (the short note shown next to DATE TBA) */
export function soonNote(text?: string) {
  const t = (text ?? "").replace(/^dates? (to be )?announced\s*/i, "").trim();
  return /soon/i.test(t) ? "" : t;   // "Dates out soon" says nothing more than DATE TBA
}

export function duration(min: number) {
  if (min < 60) return `${min} min`;
  const h = Math.floor(min / 60), m = min % 60;
  return m ? `${h} hr ${m} min` : `${h} ${h === 1 ? "hr" : "hrs"}`;
}

export function initials(name: string) {
  return name.split(/\s+/).filter((w) => /^\p{L}/u.test(w)).slice(0, 2).map((w) => w[0]!.toUpperCase()).join("");
}
