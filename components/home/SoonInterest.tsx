"use client";
import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { useState, useTransition } from "react";
import { registerInterest } from "@/lib/actions/interest";

type Props = {
  eventId: string;
  title: string;
  /** the event page, used when the database is not connected yet */
  href: string;
  /** "off": database not connected yet; "out": signed out; "in": signed in */
  state: "off" | "out" | "in";
  already: boolean;
};

/** "Interested" in the coming-soon strip: saves right here and turns into "✓ Interested", without opening the event page.
 *  The "similar events" consent stays unticked here (it is only offered, never assumed, on the event page). */
export default function SoonInterest({ eventId, title, href, state, already }: Props) {
  const [done, setDone] = useState(already);
  const [failed, setFailed] = useState(false);
  const [pending, start] = useTransition();
  const path = usePathname();
  const router = useRouter();

  if (state === "off") return <Link className="btn small" href={`${href}#interest`} aria-label={`I'm interested in ${title}`}>Interested</Link>;
  if (done) return <button type="button" className="btn small ghost soon-done" disabled aria-label={`You are on the list for ${title}`}>✓ Interested</button>;

  return (
    <button type="button" className="btn small" disabled={pending} aria-label={`I'm interested in ${title}`}
      title={failed ? "Could not save that. Tap to try again." : "We will message you once, when the date is out."}
      onClick={() => {
        if (state === "out") { router.push(`/signin?next=${encodeURIComponent(path)}`); return; }
        start(async () => {
          const r = await registerInterest(eventId, false, path);
          if (r.ok) setDone(true);
          else if (r.error === "sign_in") router.push(`/signin?next=${encodeURIComponent(path)}`);
          else setFailed(true);
        });
      }}>{pending ? "Saving…" : failed ? "Try again" : "Interested"}</button>
  );
}
