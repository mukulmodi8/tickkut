"use client";
import { useEffect, useRef, useState } from "react";

/** A yellow ticket stub on top of a freshly confirmed ticket. It tears off when tapped, or by itself after a moment.
 *  Shown once per booking on this phone (remembered in localStorage). Shown on My bookings above a just-booked ticket. */
export default function TearStub({ bookingId, admit, auto = true }: { bookingId: string; admit?: number; auto?: boolean }) {
  const [state, setState] = useState<"hidden" | "ready" | "torn" | "done" | "gone">("hidden");
  const done = useRef(false);

  useEffect(() => {
    if (matchMedia("(prefers-reduced-motion: reduce)").matches || seen(bookingId)) return;
    setState("ready");
  }, [bookingId]);

  const tear = () => {
    if (done.current) return;
    done.current = true;
    markSeen(bookingId);
    setState("torn");
    setTimeout(() => setState("done"), 700);
    setTimeout(() => setState("gone"), 1300); // in case animationend does not fire
  };

  useEffect(() => {
    if (state !== "ready" || !auto) return;
    const t = setTimeout(tear, 1600);
    return () => clearTimeout(t);
  });

  if (state === "hidden" || state === "gone") return null;
  return (
    <div className={`stub-wrap${state === "done" ? " done" : ""}`}>
      <span className="stub-hint">Tap to tear</span>
      <button type="button" className={`stub${state === "torn" || state === "done" ? " torn" : ""}`} onClick={tear}
        onAnimationEnd={() => setState("gone")} aria-label="Tear off the ticket stub">
        <span>Tickkut · Admit{admit ? ` ${admit}` : ""}</span>
        <small>Enjoy the event ★</small>
      </button>
    </div>
  );
}

const KEY = "tk_torn";
function seen(id: string) {
  try { return (JSON.parse(localStorage.getItem(KEY) || "[]") as string[]).includes(id); } catch { return false; }
}
function markSeen(id: string) {
  try {
    const s = JSON.parse(localStorage.getItem(KEY) || "[]") as string[];
    localStorage.setItem(KEY, JSON.stringify([...s, id].slice(-50)));
  } catch { /* private mode: ignore */ }
}
