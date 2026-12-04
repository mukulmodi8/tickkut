"use client";
import { useState } from "react";

/** Opens the phone's share sheet, or copies the link where there is none. */
export default function ShareButton({ path, title, label = "Share" }: { path: string; title: string; label?: string }) {
  const [done, setDone] = useState(false);
  async function share() {
    const url = new URL(path, location.origin).toString();
    try {
      if (navigator.share) await navigator.share({ title, url });
      else { await navigator.clipboard.writeText(url); setDone(true); setTimeout(() => setDone(false), 2200); }
    } catch { /* the person closed the share sheet */ }
  }
  return <button type="button" className="btn ghost small share-btn" onClick={share}>{done ? "Link copied" : label}</button>;
}
