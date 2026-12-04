"use client";
import Link from "next/link";
import { useState, useTransition } from "react";
import { registerInterest } from "@/lib/actions/interest";
import { SITE } from "@/lib/site";

type Props = {
  eventId: string;
  /** where to come back to after sign-in, e.g. /events/sourdough-baking-class */
  path: string;
  /** "off": database not connected yet; "out": signed out; "in": signed in */
  state: "off" | "out" | "in";
  already?: boolean;
};

/** "I'm interested" for coming-soon events, with the consent tick (never pre-ticked). Saved in the interest table once signed in. */
export default function InterestButton({ eventId, path, state, already = false }: Props) {
  const [similar, setSimilar] = useState(false);
  const [done, setDone] = useState(already);
  const [err, setErr] = useState("");
  const [pending, start] = useTransition();

  if (done) return <div className="interest"><button type="button" className="btn small" disabled>✓ You&apos;re on the list</button>
    <p className="note">We will message you once, when the date is out. Change this any time in <Link href="/account">your account</Link>.</p></div>;

  const tick = (
    <label className="consent">
      <input type="checkbox" checked={similar} onChange={(e) => setSimilar(e.target.checked)} />
      <span>{SITE.interestConsentText}</span>
    </label>
  );

  if (state === "out") {
    return (
      <div className="interest">
        <Link className="btn small" href={`/signin?next=${encodeURIComponent(`${path}#interest`)}`}>I&apos;m interested</Link>
        <p className="note">Sign in first (Google, mobile or email), so we know where to send the date.</p>
      </div>
    );
  }

  return (
    <div className="interest">
      <button type="button" className="btn small" disabled={pending} onClick={() => {
        if (state === "off") { setErr("Saving switches on once the Tickkut database is connected."); return; }
        start(async () => {
          const r = await registerInterest(eventId, similar, path);
          if (r.ok) setDone(true); else setErr(r.error === "sign_in" ? "Please sign in again." : "Could not save that. Please try again.");
        });
      }}>{pending ? "Saving…" : "I'm interested"}</button>
      {tick}
      {err && <p className="note">{err}</p>}
    </div>
  );
}
