"use client";
import { useRef, useState, useTransition } from "react";
import { checkIn, undoCheckIn, type CheckInResult } from "@/lib/actions/host";
import { time } from "@/lib/format";
import QrScan from "./QrScan";

type G = { id: string; name: string; code: string; qty: number; checkedIn: number; items: string };

const SAY: Record<CheckInResult["result"], (r: CheckInResult) => string> = {
  ok: (r) => (r.qty ?? 1) > 1 ? `${r.checked_in} of ${r.qty} people in` : "Let them in",
  already: (r) => `Already checked in${r.checked_in_at ? ` at ${time(r.checked_in_at)}` : ""}. Every ticket on this code is used.`,
  not_found: () => "No ticket with this code for this event. Check the code, or ask for the name the booking is under.",
  date_cancelled: () => "This booking is for a date you called off.",
  wrong_day: (r) => `This ticket is for another date${r.starts_at ? ` (${new Date(r.starts_at).toLocaleDateString("en-IN", { timeZone: "Asia/Kolkata", day: "numeric", month: "short" })}, ${time(r.starts_at)})` : ""}.`,
  error: () => "Could not check. Is the internet on? Try again.",
};

/** Ticket QR scanner and big code box for the door, the last result, and today's guests (tap to let in, undo a mistake). */
export default function CheckIn({ eventId, guests: initial }: { eventId: string; guests: G[] }) {
  const [guests, setGuests] = useState(initial);
  const [code, setCode] = useState("");
  const [last, setLast] = useState<CheckInResult | null>(null);
  const [filter, setFilter] = useState("");
  const [scan, setScan] = useState(false);
  const [busy, start] = useTransition();
  const box = useRef<HTMLInputElement>(null);
  const people = guests.reduce((n, g) => n + g.qty, 0);
  const inside = guests.reduce((n, g) => n + g.checkedIn, 0);

  const run = (c: string, n?: number) => start(async () => {
    const r = await checkIn(eventId, c, n);
    setLast({ ...r, code: r.code ?? c });
    if (r.result === "ok" || r.result === "already") {
      setGuests((gs) => gs.map((g) => (g.code === r.code ? { ...g, checkedIn: r.checked_in ?? g.checkedIn } : g)));
    }
    if (r.result === "ok") setCode("");
    if (!scan) box.current?.focus();
  });
  const undo = (g: G) => start(async () => {
    if (await undoCheckIn(g.id)) { setGuests((gs) => gs.map((x) => (x.id === g.id ? { ...x, checkedIn: 0 } : x))); setLast(null); }
  });

  const shown = guests.filter((g) => !filter || g.name.toLowerCase().includes(filter.toLowerCase()) || g.code.includes(filter.toUpperCase()));
  const tone = !last ? "" : last.result === "ok" ? "ok" : last.result === "already" ? "warn" : "bad";

  return (
    <div className="ci">
      <form className="panel ci-box" onSubmit={(e) => { e.preventDefault(); if (code.length >= 4) run(code); }}>
        {scan ? <QrScan onCode={(c) => { setCode(c); run(c); }} onClose={() => setScan(false)} />
          : <button type="button" className="btn ci-scan-btn" onClick={() => setScan(true)}>Scan ticket QR</button>}
        <label htmlFor="ci-code">{scan ? "Or type the entry code" : "Entry code"}</label>
        <div className="ci-in">
          <input id="ci-code" ref={box} value={code} autoFocus={!scan} autoComplete="off" autoCapitalize="characters" spellCheck={false} maxLength={8}
            inputMode="text" placeholder="A1B2C3" onChange={(e) => setCode(e.target.value.toUpperCase().replace(/[^A-Z0-9]/g, ""))} />
          <button className="btn" disabled={busy || code.length < 4}>{busy ? "Checking…" : "Let in"}</button>
        </div>
        {last && (
          <div className={`ci-result ${tone}`} role="status" aria-live="assertive">
            <b>{last.result === "ok" ? "✓ " : last.result === "already" ? "! " : "✕ "}{last.name || last.code}</b>
            <span>{SAY[last.result](last)}</span>
            {last.result === "ok" && (last.checked_in ?? 0) < (last.qty ?? 0) && (
              <button type="button" className="btn small ghost" onClick={() => run(last.code!, 1)}>+1 more person on this code</button>
            )}
          </div>
        )}
        <p className="ci-count"><b>{inside}</b> of {people} people checked in</p>
      </form>

      {guests.length > 0 && (
        <section className="panel ci-list">
          <div className="ci-list-head"><h2>Today&apos;s guests</h2>
            <input value={filter} onChange={(e) => setFilter(e.target.value)} placeholder="Search name or code" aria-label="Search guests" /></div>
          <ul>
            {shown.map((g) => (
              <li key={g.id} className={g.checkedIn >= g.qty ? "in" : ""}>
                <span><b>{g.name}</b><small>{g.items} · <code>{g.code}</code></small></span>
                {g.checkedIn >= g.qty
                  ? <span className="ci-done">✓ In <button type="button" className="linkish" onClick={() => undo(g)} disabled={busy}>Undo</button></span>
                  : <button type="button" className="btn small" onClick={() => run(g.code)} disabled={busy}>{g.checkedIn ? `${g.checkedIn}/${g.qty} · Let rest in` : "Let in"}</button>}
              </li>
            ))}
          </ul>
        </section>
      )}
    </div>
  );
}
