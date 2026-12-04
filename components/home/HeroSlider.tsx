"use client";
import Link from "next/link";
import { useEffect, useState } from "react";
import { eventHref } from "@/components/EventCard";
import { PosterArt } from "@/components/Poster";
import { duration, inr, relDay, time } from "@/lib/format";
import type { EventSummary } from "@/lib/types";

/** Featured banner: one event at a time on its own colours, changing every 5.5 seconds (not with "reduce motion"). */
export default function HeroSlider({ events }: { events: EventSummary[] }) {
  const [on, setOn] = useState(0);
  const n = events.length;
  useEffect(() => {
    if (n < 2 || matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    const t = setInterval(() => setOn((i) => (i + 1) % n), 5500);
    return () => clearInterval(t);
  }, [n, on]);
  if (!n) return null;
  return (
    <section className="hero" aria-label="Featured" aria-roledescription="carousel">
      {events.map((e, i) => (
        <div key={e.id} className={`slide${i === on ? " on" : ""}`} aria-hidden={i !== on} inert={i !== on}>
          <div className="slide-bg" style={{ background: `linear-gradient(120deg, ${e.colors[0]}, ${e.colors[1]})` }} />
          <div className="wrap">
            <div className="slide-text">
              <span className="kicker">{e.kind === "workshop" ? "Workshop" : "Event"} · {e.category}</span>
              <h2>{e.title}</h2>
              <div className="tagline">{e.tagline}</div>
              <div className="meta">
                <span className="pill-meta">{relDay(e.nextStart)}, {time(e.nextStart)}</span>
                <span className="pill-meta">{duration(e.durationMin)}</span>
                <span className="pill-meta">{e.area}</span>
                <span className="pill-meta">{e.fromPaise === 0 ? "Free" : `from ${inr(e.fromPaise)}`}</span>
              </div>
              <Link className="btn" href={eventHref(e)}>Book now</Link>
            </div>
            <div className="slide-poster"><PosterArt {...e} /></div>
          </div>
        </div>
      ))}
      {n > 1 && (
        <div className="dots">
          {events.map((e, i) => (
            <button key={e.id} type="button" className={`dot${i === on ? " on" : ""}`} aria-label={`Show slide ${i + 1}`} aria-current={i === on} onClick={() => setOn(i)} />
          ))}
        </div>
      )}
    </section>
  );
}
