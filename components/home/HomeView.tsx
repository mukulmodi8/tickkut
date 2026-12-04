"use client";
import Link from "next/link";
import { useSearchParams } from "next/navigation";
import { useMemo, useState } from "react";
import EventCard, { eventHref } from "@/components/EventCard";
import RotatingLine from "@/components/fx/RotatingLine";
import { dayKey } from "@/lib/format";
import type { EventKind, EventSummary } from "@/lib/types";

const DATES = [["any", "Any date"], ["today", "Today"], ["tomorrow", "Tomorrow"], ["weekend", "This weekend"], ["week", "Next 7 days"]] as const;
type DateKey = (typeof DATES)[number][0];

/** true if the event's next start falls in the chosen range (India time) */
function inRange(iso: string, k: DateKey, now = new Date()) {
  if (k === "any") return true;
  const d = dayKey(iso), day = (n: number) => dayKey(new Date(now.getTime() + n * 864e5));
  if (k === "today") return d === day(0);
  if (k === "tomorrow") return d === day(1);
  if (k === "week") return d >= day(0) && d <= day(7);
  // weekend: the coming Saturday and Sunday (today counts if it is one)
  const wd = new Date(now.toLocaleString("en-US", { timeZone: "Asia/Kolkata" })).getDay();
  const toSat = wd === 0 ? -1 : 6 - wd;
  return d === day(toSat) || d === day(toSat + 1);
}

/** the header search: every word must appear in the title, category, area, host or tagline */
function matches(e: EventSummary, q: string) {
  const hay = `${e.title} ${e.category} ${e.area} ${e.host.name} ${e.tagline}`.toLowerCase();
  return q.toLowerCase().split(/\s+/).filter(Boolean).every((w) => hay.includes(w));
}

export default function HomeView({ events, city, kind }: { events: EventSummary[]; city: string; kind?: EventKind }) {
  const q = useSearchParams().get("q") ?? "";
  const [date, setDate] = useState<DateKey>("any");
  const [cat, setCat] = useState("All");
  const cats = useMemo(() => ["All", ...new Set(events.map((e) => e.category))], [events]);
  const shown = events.filter((e) => (cat === "All" || e.category === cat) && inRange(e.nextStart, date) && matches(e, q));
  const heading = kind === "workshop" ? `Workshops in ${city}` : kind === "event" ? `Local events in ${city}` : `Happening in ${city}`;
  const clear = () => { setDate("any"); setCat("All"); if (q) window.history.replaceState(null, "", location.pathname); };

  return (
    <section className="wrap section" aria-labelledby="events-h">
      <div className="sec-head">
        <h2 id="events-h">{heading}</h2>
        <span className="muted" aria-live="polite">{shown.length} {shown.length === 1 ? "result" : "results"}{q ? ` for “${q}”` : ""}</span>
      </div>
      <RotatingLine items={events.slice(0, 8).map((e) => ({ title: e.title, href: eventHref(e) }))} />
      <div className="filters">
        <div className="filter-row">
          <span>When</span>
          <div className="chips" role="group" aria-label="When">
            {DATES.map(([k, label]) => (
              <button key={k} type="button" className="chip" aria-pressed={date === k} onClick={() => setDate(k)}>{label}</button>
            ))}
          </div>
        </div>
        {cats.length > 2 && (
          <div className="filter-row">
            <span>Category</span>
            <div className="chips" role="group" aria-label="Category">
              {cats.map((c) => (
                <button key={c} type="button" className="chip" aria-pressed={cat === c} onClick={() => setCat(c)}>{c}</button>
              ))}
            </div>
          </div>
        )}
      </div>
      {shown.length ? (
        <div className="grid">{shown.map((e) => <EventCard key={e.id} event={e} />)}</div>
      ) : (
        <div className="empty">
          <p className="empty-big">No events match {q ? "this search" : "these filters"}.</p>
          <p>Try another date or category, or host one yourself.</p>
          <div className="empty-actions center">
            <button type="button" className="btn" onClick={clear}>Clear filters</button>
            <Link className="btn ghost" href="/for-hosts">Host an event</Link>
          </div>
        </div>
      )}
    </section>
  );
}
