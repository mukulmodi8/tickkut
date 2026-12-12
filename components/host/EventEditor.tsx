"use client";
import Link from "next/link";
import { startTransition, useActionState, useEffect, useRef, useState } from "react";
import { PosterArt } from "@/components/Poster";
import { cancelDate, deleteDraft, nextPhase, saveEvent, setPoster, type NextPhaseState, type SaveState } from "@/lib/actions/host";
import { posterPublicUrl } from "@/lib/poster";
import { supabaseBrowser } from "@/lib/supabase/browser";
import { duration, inr, longDate, time } from "@/lib/format";
import type { EditorEvent, EditorSession, EditorTier } from "@/lib/host";
import type { EventKind, EventStatus, GuestQuestion } from "@/lib/types";

type Cat = { name: string; kind: EventKind; icon: string };

/** Colour sets for the generated poster (until poster uploads open). */
const PALETTES: [string, string, string][] = [
  ["#9f1239", "#e11d48", "#ffc21a"], ["#5b21b6", "#db2777", "#fbbf24"], ["#0f766e", "#22c55e", "#fde047"],
  ["#1e3a8a", "#0ea5e9", "#fcd34d"], ["#7c2d12", "#ea580c", "#fde68a"], ["#3f3f46", "#a21caf", "#f9a8d4"],
];

const Q_KINDS: [GuestQuestion["kind"], string][] = [
  ["text", "Short answer"], ["long", "Paragraph (long answer)"], ["yes_no", "Yes / No"], ["number", "Number"],
  ["choice", "Pick one"], ["multi", "Tick any (checkboxes)"], ["agree", "Rule to tick"],
];

/** India time <-> the value of an <input type="datetime-local"> */
const toLocal = (iso: string) => new Date(new Date(iso).getTime() + 330 * 60000).toISOString().slice(0, 16);
const fromLocal = (v: string) => (v ? `${v}:00+05:30` : "");
const nowLocal = () => toLocal(new Date().toISOString());

/** Event lengths in the "How long" list: every 15 minutes up to 4 hours, every half hour up to 12, then a full day. */
const LENGTHS = [...Array.from({ length: 16 }, (_, i) => (i + 1) * 15), ...Array.from({ length: 16 }, (_, i) => 270 + i * 30), 1440];

const KINDS: { kind: EventKind; name: string; what: string; eg: string }[] = [
  { kind: "workshop", name: "Workshop", what: "People learn or make something", eg: "Pottery, photography, cooking, yoga" },
  { kind: "event", name: "Local event", what: "People meet, watch or take part", eg: "Open mic, board games, walks, parties" },
];

const STATUS_HELP: Partial<Record<EventStatus, string>> = {
  draft: "Only you can see it.",
  coming_soon: "Guests see \"Date to be announced\" and can tap Interested.",
  published: "Guests can see it and book.",
};

export default function EventEditor({ initial, cats, hostCity, saved }: { initial: EditorEvent; cats: Cat[]; hostCity: string; saved?: boolean }) {
  const [ev, setEv] = useState<EditorEvent>(initial);
  const [invite, setInvite] = useState<string | null>(null);   // null = keep the current code
  const [blankSpots, setBlankSpots] = useState(20); // seats typed before a date is picked
  const [picked, setPicked] = useState(Boolean(initial.id)); // a new event starts with neither workshop nor local event chosen
  const [opensLater, setOpensLater] = useState(Boolean(initial.bookingOpensAt));
  const [askQs, setAskQs] = useState(initial.guestQuestions.length > 0);
  const [state, action, pending] = useActionState<SaveState, FormData>(saveEvent, saved ? { saved: true } : {});
  const [status, setStatus] = useState<EventStatus>(initial.status === "published" || initial.status === "coming_soon" ? initial.status : "draft");
  const otherTiers = useRef<EditorTier[] | null>(null); // the tickets of the pricing choice not on screen, for switching back
  const set = <K extends keyof EditorEvent>(k: K, v: EditorEvent[K]) => setEv((e) => ({ ...e, [k]: v }));
  const isNew = !ev.id;
  const phased = ev.ticketMode === "phases";
  // in phase mode every date has as many spots as all the phases together
  const phaseTotal = ev.tiers.reduce((n, t) => n + (t.quantity ?? 0), 0);
  // a new event has one date; older events may have more, and those keep their list
  const live = ev.sessions.flatMap((s, i) => (s.cancelled ? [] : [{ s, i }]));
  const single = live.length <= 1;
  const only = live[0];
  const seats = phased ? phaseTotal : only?.s.capacity ?? blankSpots;
  const myCats = cats.filter((c) => c.kind === ev.kind);
  // Workshop or local event is fixed once the event has left draft (the database refuses the change too: kind_locked).
  const kindLocked = Boolean(ev.id) && initial.status !== "draft";

  // keep the form in step with what the server saved (sold counts, new ids) after a save
  useEffect(() => { setEv(initial); otherTiers.current = null; setInvite(null); setOpensLater(Boolean(initial.bookingOpensAt)); }, [initial]);

  const payload = JSON.stringify({
    id: ev.id, title: ev.title, tagline: ev.tagline, about: ev.about, kind: ev.kind, category: ev.category,
    area: ev.area, venue_name: ev.venueName, venue_is_private: ev.venueIsPrivate, full_address: ev.fullAddress, directions: ev.directions, map_link: ev.mapLink,
    colors: ev.colors, duration_min: ev.durationMin, language: ev.language, age_limit: ev.ageLimit,
    learn: ev.learn, included: ev.included, status, privacy: ev.privacy, max_per_booking: ev.maxPerBooking, late_booking_min: ev.lateBookingMin, late_booking_was: initial.lateBookingMin,
    booking_opens_at: opensLater ? ev.bookingOpensAt : "",
    guest_questions: askQs ? ev.guestQuestions.map((q) => (q.kind === "text" && q.max !== undefined ? { ...q, max: Math.min(200, Math.max(10, q.max || 80)) } : q)) : [], announce_text: ev.announceText,
    sessions: ev.sessions.filter((s) => !s.cancelled).map((s) => ({ id: s.id, starts_at: s.startsAt, capacity: phased ? Math.max(1, phaseTotal) : s.capacity })),
    // ticket types are saved cheapest first (phases keep the host's order: it is the order they go on sale)
    tiers: (phased ? ev.tiers : [...ev.tiers].sort((a, b) => a.pricePaise - b.pricePaise)).map((t, i) => ({ id: t.id, name: t.name, price_paise: t.pricePaise, note: t.note,
      ...(phased ? { quantity: t.quantity ?? 0, ends_at: i < ev.tiers.length - 1 ? t.endsAt ?? "" : "" } : {}) })),
    ticket_mode: ev.ticketMode, phase_rollover: ev.phaseRollover,
    ...(invite !== null ? { invite_code: invite } : {}),
  });

  const setSession = (i: number, patch: Partial<EditorSession>) => set("sessions", ev.sessions.map((s, j) => (j === i ? { ...s, ...patch } : s)));
  const setWhen = (startsAt: string) => {
    if (only) return startsAt ? setSession(only.i, { startsAt }) : only.s.id ? undefined : set("sessions", ev.sessions.filter((_, j) => j !== only.i));
    if (startsAt) set("sessions", [...ev.sessions, { startsAt, capacity: blankSpots }]);
  };
  // One price and Price in phases each keep their own tickets, so phases never turn into extra tickets (or the other way round).
  // Booked tickets always come along: guests hold them, so they cannot be dropped.
  const setMode = (mode: EditorEvent["ticketMode"]) => {
    if (mode === ev.ticketMode) return;
    const now = ev.tiers, first = now[0], booked = now.filter((t) => t.booked);
    const price = first?.pricePaise ?? 0;
    let next = otherTiers.current;
    if (!next && mode === "types") next = booked.length ? booked : [{ name: "Entry", pricePaise: price, note: "" }];
    if (!next) next = booked.length >= 2 ? booked : [
      { ...first, name: first?.name && first.name !== "Entry" ? first.name : "Early bird", pricePaise: price, note: first?.note ?? "", quantity: first?.quantity ?? 40 },
      { name: "Early bird 2", pricePaise: price, note: "", quantity: 30 },
      { name: "Final", pricePaise: price, note: "", quantity: 30 },
    ];
    next = [...next, ...booked.filter((b) => !next!.some((t) => t.id === b.id))];
    otherTiers.current = now;
    setEv((e) => ({ ...e, ticketMode: mode, tiers: mode === "phases" ? next!.map((t) => ({ ...t, quantity: t.quantity ?? 20 })) : next! }));
  };
  const setSeats = (n: number) => { setBlankSpots(n); if (only) setSession(only.i, { capacity: n }); };
  const setTier = (i: number, patch: Partial<EditorTier>) => set("tiers", ev.tiers.map((t, j) => (j === i ? { ...t, ...patch } : t)));
  const setQ = (i: number, patch: Partial<GuestQuestion>) => set("guestQuestions", ev.guestQuestions.map((q, j) => (j === i ? { ...q, ...patch } : q)));

  return (
    // a required field inside a closed "Add more" part would stop the save without a word, so open that part first
    <form action={action} className="ed" onInvalidCapture={(e) => (e.target as HTMLElement).closest("details")?.setAttribute("open", "")}>
      <input type="hidden" name="event" value={payload} />
      <p className="ed-legend"><Req /> Required. You can save a draft and finish later.</p>

      <fieldset className="ed-host" disabled={kindLocked}>
        <legend>What are you hosting? <Req /></legend>
        <div className="ed-host-row">
          {KINDS.map((k) => (
            <label key={k.kind}>
              <input type="radio" name="kind" required checked={picked && ev.kind === k.kind}
                onChange={() => { setPicked(true); setEv((e) => ({ ...e, kind: k.kind, category: cats.find((c) => c.kind === k.kind && c.name === e.category) ? e.category : "" })); }} />
              <span><b>{k.name}</b><strong>{k.what}</strong><small>{k.eg}</small></span>
              <em aria-hidden="true">{picked && ev.kind === k.kind ? "Chosen" : "Choose"}</em>
            </label>
          ))}
        </div>
        {kindLocked && <p>This is fixed now that the event is live. To change it, <a href="/policies/contact">write to us</a>.</p>}
      </fieldset>

      <section className="panel ed-sec">
        <h2><i>1</i> Your event</h2>
        <div className="ed-two">
          <label className="field"><span>Event name <Req /></span>
            <input value={ev.title} onChange={(e) => set("title", e.target.value)} minLength={3} maxLength={90} required placeholder="e.g. Wheel Pottery for Beginners" /></label>
          <label className="field"><span>Category <Req /></span>
            <select value={ev.category} onChange={(e) => set("category", e.target.value)} disabled={!picked} required>
              <option value="" disabled>{picked ? "Pick one" : "Choose what you're hosting first"}</option>
              {myCats.map((c) => <option key={c.name} value={c.name}>{c.name}</option>)}
            </select></label>
        </div>
        {!single && (
          <ul className="ed-rows ed-dates">
            {live.map(({ s, i }) => (
              <li key={s.id ?? `new-${i}`}>
                <When value={s.startsAt} saved={Boolean(s.id)} required onChange={(v) => { if (v) setSession(i, { startsAt: v }); }} />
                <label className="field"><span>Seats <Req /></span>
                  <input type="number" min={Math.max(1, s.sold ?? 0)} max={5000} value={(phased ? phaseTotal : s.capacity) || ""} disabled={phased}
                    title={phased ? "Set by your phases in step 3" : undefined} onChange={(e) => setSession(i, { capacity: Number(e.target.value) })} required /></label>
                <div className="ed-row-end">
                  {s.booked ? <><span className="ed-sold">{s.sold} booked</span><CallOff session={s.id!} event={ev.id!} /></>
                    : <button type="button" className="linkish" onClick={() => set("sessions", ev.sessions.filter((_, j) => j !== i))}>Remove</button>}
                </div>
              </li>
            ))}
          </ul>
        )}
        <div className="ed-three">
          {single && <When key={only?.s.id ?? "new"} value={only?.s.startsAt ?? ""} saved={Boolean(only?.s.id)} required={Boolean(only?.s.id) || status === "published"} onChange={setWhen} />}
          <label className="field"><span>How long <Req /></span>
            <select value={ev.durationMin} onChange={(e) => set("durationMin", Number(e.target.value))}>
              {(LENGTHS.includes(ev.durationMin) ? LENGTHS : [...LENGTHS, ev.durationMin].sort((a, b) => a - b)).map((m) => <option key={m} value={m}>{duration(m)}</option>)}
            </select></label>
        </div>
        {single && only?.s.booked && <div className="ed-booked"><span className="ed-sold">{only.s.sold} booked</span><CallOff session={only.s.id!} event={ev.id!} /></div>}
        {ev.sessions.filter((s) => s.cancelled).map((s) => <p key={s.id} className="muted fine">Called off: {longDate(s.startsAt)}, {time(s.startsAt)}</p>)}
      </section>

      <section className="panel ed-sec">
        <h2><i>2</i> Where is it?</h2>
        <div className="ed-two">
          <label className="field"><span>Area in {hostCity} <Req /></span>
            <input value={ev.area} onChange={(e) => set("area", e.target.value)} minLength={2} maxLength={60} required placeholder="e.g. Napier Town" /></label>
          <label className="field"><span>Venue name <small>(optional)</small></span>
            <input value={ev.venueName} onChange={(e) => set("venueName", e.target.value)} maxLength={80} placeholder="e.g. Mitti Studio" /></label>
        </div>
        <label className="field"><span>Full address <small>(guests see it on their ticket)</small></span>
          <textarea value={ev.fullAddress} onChange={(e) => set("fullAddress", e.target.value)} rows={2} maxLength={300} placeholder="House or shop number, floor, building, street" /></label>
        <div className="ed-two">
          <label className="field"><span>Landmark or how to reach <small>(optional)</small></span>
            <input value={ev.directions} onChange={(e) => set("directions", e.target.value)} maxLength={200} placeholder="e.g. Blue gate, opposite the temple" /></label>
          <label className="field"><span>Google Maps link <small>(optional)</small></span>
            <input value={ev.mapLink} onChange={(e) => set("mapLink", e.target.value)} maxLength={300} inputMode="url" placeholder="https://maps.app.goo.gl/…" /></label>
        </div>
        <label className="ed-check"><input type="checkbox" checked={ev.venueIsPrivate} onChange={(e) => set("venueIsPrivate", e.target.checked)} />
          <span><b>It&apos;s a home or private place</b><small>Hides the venue name too. Guests see only the area until they book.</small></span></label>
      </section>

      <section className="panel ed-sec">
        <h2><i>3</i> How do you want to price it?</h2>
        <div className="ed-seg" role="radiogroup" aria-label="How do you want to price it?">
          <button type="button" role="radio" aria-checked={!phased} onClick={() => setMode("types")}>One price<small>The price stays the same until the event</small></button>
          <button type="button" role="radio" aria-checked={phased} onClick={() => setMode("phases")}>Price in phases<small>Early buyers pay less, then the price goes up</small></button>
        </div>
        {phased ? <Phases ev={ev} setTier={setTier} set={set} live={!!ev.id && initial.ticketMode === "phases" && initial.status === "published"} /> : <>
          <ul className="ed-rows ed-tiers">
            {ev.tiers.map((t, i) => (
              <li key={t.id ?? `t-${i}`}>
                <label className="field"><span>Ticket name <Req /></span>
                  <input value={t.name} onChange={(e) => setTier(i, { name: e.target.value })} maxLength={40} required placeholder="e.g. Entry" /></label>
                <label className="field"><span>Price (₹) <Req /></span>
                  <input type="number" min={0} max={100000} value={t.pricePaise / 100} onChange={(e) => setTier(i, { pricePaise: Math.round(Number(e.target.value) * 100) })} required /></label>
                {ev.tiers.length === 1 && single && <Seats value={seats} min={only?.s.sold} onChange={setSeats} />}
                {(ev.tiers.length > 1 || initial.tiers.some((x) => x.note)) && (
                  <label className="field ed-wide"><span>Note <small>(optional)</small></span>
                    <input value={t.note} onChange={(e) => setTier(i, { note: e.target.value })} maxLength={80} placeholder="e.g. Entry for two people" /></label>
                )}
                {ev.tiers.length > 1 && <div className="ed-row-end">
                  {t.booked ? <span className="ed-sold" title="Booked tickets cannot be removed">Booked</span>
                    : <button type="button" className="linkish" onClick={() => set("tiers", ev.tiers.filter((_, j) => j !== i))}>Remove</button>}
                </div>}
              </li>
            ))}
          </ul>
          {ev.tiers.length > 1 && single && <div className="ed-three"><Seats value={seats} min={only?.s.sold} onChange={setSeats} note="(shared by all)" /></div>}
          {ev.tiers.length < 10 && <div><button type="button" className="btn ghost small" onClick={() => set("tiers", [...ev.tiers, { name: "", pricePaise: 0, note: "" }])}>+ Add another ticket, like Couple or VIP</button></div>}
        </>}
        <p className="ed-see"><b>Guests see</b> {guestsSee(ev, single ? seats : null)}</p>
        <p className="muted fine">Price 0 makes a ticket free. On paid tickets guests also pay a small convenience fee; you get your full price.</p>
      </section>

      <section className="panel ed-sec">
        <h2><i>4</i> When can people book?</h2>
        <div className="ed-three ed-stack">
          <label className="field"><span>Booking opens</span>
            <select value={opensLater ? "later" : "now"} onChange={(e) => setOpensLater(e.target.value === "later")}>
              <option value="now">As soon as it&apos;s on sale</option>
              <option value="later">On a date I pick</option>
            </select></label>
          {opensLater && <label className="field"><span>Opens on <Req /></span>
            <input type="datetime-local" value={ev.bookingOpensAt ? toLocal(ev.bookingOpensAt) : ""} onChange={(e) => set("bookingOpensAt", fromLocal(e.target.value))} required /></label>}
          <label className="field"><span>Booking closes</span>
            <select value={ev.lateBookingMin} onChange={(e) => set("lateBookingMin", Number(e.target.value))}>
              <option value={0}>When the event starts</option>
              <option value={15}>15 minutes after it starts</option>
              <option value={30}>30 minutes after it starts</option>
              <option value={60}>1 hour after it starts</option>
            </select></label>
          <label className="field"><span>Most tickets per booking <Req /></span>
            <input type="number" min={1} max={20} value={ev.maxPerBooking || ""} onChange={(e) => set("maxPerBooking", Number(e.target.value))} required /></label>
        </div>
        {opensLater && <p className="muted fine">Once the event is on sale, guests can see it and the opening time, but cannot book before then.</p>}
        {ev.lateBookingMin > 0 && <p className="muted fine">Latecomers can scan your QR poster at the door and book on their phone until then.</p>}
      </section>

      <section className="panel ed-sec">
        <h2><i>5</i> Add more <small>(optional)</small></h2>
        <Fold title="Photo and description" sub={[ev.posterPath && "Photo added", ev.tagline && "Short line added", ev.about && "Description added"].filter(Boolean).join(", ") || "Poster photo, short line, about the event"}>
          <label className="field"><span>One short line <small>(shown on the card)</small></span>
            <input value={ev.tagline} onChange={(e) => set("tagline", e.target.value)} maxLength={140} placeholder="Get your hands muddy, take home a bowl." /></label>
          <label className="field"><span>About the event</span>
            <textarea value={ev.about} onChange={(e) => set("about", e.target.value)} rows={5} maxLength={4000} placeholder="What happens, who it is for, what to bring." /></label>
        <PosterUpload ev={ev} onChange={(p) => set("posterPath", p)} />
        <div className="field"><span>Poster colours <small>(used when there is no photo)</small></span>
          <div className="ed-pal" role="radiogroup" aria-label="Poster colours">
            {PALETTES.map((p) => (
              <button type="button" key={p.join()} role="radio" aria-checked={p.join() === ev.colors.join()} onClick={() => set("colors", p)}
                style={{ background: `linear-gradient(140deg, ${p[0]}, ${p[1]} 60%, ${p[2]})` }} aria-label={`Colours ${p.join(", ")}`} />
            ))}
          </div>
          <small className="muted">Without a photo, we draw a poster from your title in these colours.</small>
        </div>
        </Fold>
        <Fold title="Details" sub={[ev.language, ev.ageLimit].filter(Boolean).join(", ") || "Language, age, what's included"}>
          <div className="ed-two">
            <label className="field"><span>Language</span>
              <input value={ev.language} onChange={(e) => set("language", e.target.value)} maxLength={40} placeholder="Hindi, English" /></label>
            <label className="field"><span>Age</span>
              <input value={ev.ageLimit} onChange={(e) => set("ageLimit", e.target.value)} maxLength={40} placeholder="All ages / 18+" /></label>
          </div>
        <ListField label={ev.kind === "workshop" ? "What you'll learn" : "What you'll do"} items={ev.learn} onChange={(v) => set("learn", v)} placeholder="One point per line" />
        <ListField label="What's included" items={ev.included} onChange={(v) => set("included", v)} placeholder="e.g. Tea and snacks" />
        </Fold>
        <Fold title="Questions for guests" sub={askQs && ev.guestQuestions.length ? `${ev.guestQuestions.length} added` : "Instagram ID, veg or non-veg"}>
        <label className="ed-check"><input type="checkbox" checked={askQs} onChange={(e) => setAskQs(e.target.checked)} />
          <span><b>Ask guests a few questions when they book</b><small>For example Instagram ID or veg / non-veg. Only you see the answers. We never allow questions about ID numbers, bank details, passwords, religion, caste or health.</small></span></label>
        {askQs && (
          <>
            <ul className="ed-qs">
              {ev.guestQuestions.map((q, i) => (
                <li key={q.id}>
                  <div className="ed-two">
                    <label className="field"><span>{q.kind === "agree" ? "Rule guests must tick" : "Question"} <Req /></span>
                      <input value={q.label} onChange={(e) => setQ(i, { label: e.target.value })} maxLength={160} required
                        placeholder={q.kind === "agree" ? "I will respect everyone's privacy" : "Your Instagram ID"} /></label>
                    <label className="field"><span>Answer type</span>
                      <select value={q.kind} onChange={(e) => {
                        const kind = e.target.value as GuestQuestion["kind"];
                        const listed = kind === "choice" || kind === "multi";
                        setQ(i, { kind, required: kind === "agree" ? true : q.required, choices: listed ? (q.choices?.length ? q.choices : ["", ""]) : undefined, other: listed ? q.other : undefined, max: kind === "text" ? q.max : undefined });
                      }}>{Q_KINDS.map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select></label>
                  </div>
                  {(q.kind === "choice" || q.kind === "multi") && (
                    <ListField label={q.kind === "multi" ? "Options guests can tick" : "Choices"} items={q.choices ?? []} onChange={(v) => setQ(i, { choices: v })} placeholder="One option per line (2 to 8)" />
                  )}
                  {q.kind === "text" && (
                    <label className="field ed-max"><span>Most characters <small>(10 to 200)</small></span>
                      <input type="number" min={10} max={200} value={q.max ?? 80} onChange={(e) => setQ(i, { max: e.target.value === "" ? undefined : Math.round(Number(e.target.value)) })} /></label>
                  )}
                  {q.kind === "long" && <small className="muted">Guests get a big box for up to 1,000 characters (plain text).</small>}
                  <div className="ed-qfoot">
                    {q.kind !== "agree" && <label className="ed-inline"><input type="checkbox" checked={q.required} onChange={(e) => setQ(i, { required: e.target.checked })} /> {q.kind === "multi" ? "Must tick at least one" : "Required"}</label>}
                    {(q.kind === "choice" || q.kind === "multi") && <label className="ed-inline"><input type="checkbox" checked={!!q.other} onChange={(e) => setQ(i, { other: e.target.checked })} /> Add &quot;Other&quot;</label>}
                    <button type="button" className="linkish" onClick={() => set("guestQuestions", ev.guestQuestions.filter((_, j) => j !== i))}>Remove</button>
                  </div>
                </li>
              ))}
            </ul>
            <button type="button" className="btn ghost small" onClick={() => set("guestQuestions", [...ev.guestQuestions, { id: `q${Date.now().toString(36)}`, label: "", kind: "text", required: false }])}>+ Add a question</button>
          </>
        )}
        </Fold>
        <Fold title="Who can see it" sub={ev.privacy === "public" ? "Public" : "Link only"}>
        <div className="ed-seg" role="radiogroup" aria-label="Who can see it">
          <button type="button" role="radio" aria-checked={ev.privacy === "public"} onClick={() => set("privacy", "public")}>Public<small>Listed on Tickkut for everyone</small></button>
          <button type="button" role="radio" aria-checked={ev.privacy === "link_only"} onClick={() => set("privacy", "link_only")}>Link only<small>Hidden; only people with the link can book</small></button>
          <button type="button" role="radio" aria-checked={false} disabled>Approval needed<small>Coming soon</small></button>
        </div>
        {ev.privacy === "link_only" && (
          <label className="field"><span>Invite code <small>(optional, guests type it to book)</small></span>
            <input value={invite ?? ""} onChange={(e) => setInvite(e.target.value.toUpperCase().replace(/\s/g, ""))} minLength={6} maxLength={20}
              placeholder={ev.hasInviteCode ? "A code is set. Type a new one to change it" : "e.g. ROOF24, or leave empty"} />
            {ev.hasInviteCode && invite === null && <button type="button" className="linkish" onClick={() => setInvite("")}>Remove the code</button>}
          </label>
        )}
        </Fold>
      </section>

      <section className="panel ed-sec">
        <div className="ed-save">
          <div className="ed-seg" role="radiogroup" aria-label="Status">
            <button type="button" role="radio" aria-checked={status === "draft"} onClick={() => setStatus("draft")}>Draft</button>
            <button type="button" role="radio" aria-checked={status === "coming_soon"} onClick={() => setStatus("coming_soon")}>Coming soon</button>
            <button type="button" role="radio" aria-checked={status === "published"} onClick={() => setStatus("published")}>On sale</button>
          </div>
          <button className="btn" disabled={pending}>{pending ? "Saving…" : isNew ? "Save event" : "Save changes"}</button>
        </div>
        <p className="muted fine" aria-live="polite">{STATUS_HELP[status]}</p>
        {status === "coming_soon" && (
          <label className="field"><span>When will dates be out? <Req /></span>
            <input value={ev.announceText} onChange={(e) => set("announceText", e.target.value)} maxLength={60} placeholder="e.g. in January" required /></label>
        )}
        {state.error && <p className="form-err" role="alert">{state.error}</p>}
        {state.saved && !pending && <p className="ed-ok" role="status">Saved.{status !== "published" && " Use Preview below to see it as guests will, before you put it on sale."}</p>}
        {isNew && <p className="muted fine">Save once to preview how guests will see it.</p>}
        <div className="ed-bar">
          <Link className="btn ghost" href="/host">Back to dashboard</Link>
          {ev.id && <Link className="hostlink" href={`/host/events/${ev.id}/preview`} target="_blank" title="Shows the last saved version">Preview</Link>}
          {ev.id && initial.status === "draft" && <DeleteDraft event={ev.id} />}
          {ev.id && initial.status !== "draft" && <Link className="hostlink" href={ev.privacy === "public" ? `/events/${ev.slug}` : `/e/${ev.code}`} target="_blank">View page</Link>}
        </div>
      </section>
    </form>
  );
}

/** Event date and start time as two boxes. Reports an ISO time once both are filled, "" while one is missing. */
function When({ value, saved, required, onChange }: { value: string; saved: boolean; required: boolean; onChange: (iso: string) => void }) {
  const [day, setDay] = useState(value ? toLocal(value).slice(0, 10) : "");
  const [at, setAt] = useState(value ? toLocal(value).slice(11) : "");
  const started = saved && value !== "" && new Date(value) < new Date(); // a date that has begun cannot move
  const change = (d: string, t: string) => { setDay(d); setAt(t); onChange(d && t ? fromLocal(`${d}T${t}`) : ""); };
  const need = required || Boolean(day || at);
  return (
    <>
      <label className="field"><span>Event date <Req /></span>
        <input type="date" value={day} min={saved ? undefined : nowLocal().slice(0, 10)} disabled={started} required={need} onChange={(e) => change(e.target.value, at)} /></label>
      <label className="field"><span>Starts at <Req /></span>
        <input type="time" value={at} disabled={started} required={need} onChange={(e) => change(day, e.target.value)} /></label>
    </>
  );
}

function Seats({ value, min, note, onChange }: { value: number; min?: number; note?: string; onChange: (n: number) => void }) {
  return (
    <label className="field"><span>Total seats <Req />{note && <small> {note}</small>}</span>
      <input type="number" min={Math.max(1, min ?? 0)} max={5000} value={value || ""} onChange={(e) => onChange(Number(e.target.value))} required /></label>
  );
}

/** One folded part of "Add more". */
function Fold({ title, sub, children }: { title: string; sub: string; children: React.ReactNode }) {
  return (
    <details className="ed-fold">
      <summary><span><b>{title}</b><small>{sub}</small></span></summary>
      <div className="ed-fold-in">{children}</div>
    </details>
  );
}

/** The plain-words line under the prices. seats: null when the event has several dates, each with its own number. */
function guestsSee(ev: EditorEvent, seats: number | null) {
  const price = (p: number) => (p ? inr(p) : "free");
  if (ev.ticketMode === "phases") {
    const total = ev.tiers.reduce((n, t) => n + (t.quantity ?? 0), 0);
    return `${ev.tiers.map((t, i) => `${i ? "then" : "first"} ${t.quantity ?? 0} ${t.pricePaise ? "at " : ""}${price(t.pricePaise)}`).join(", ")} · ${total} seats in all`;
  }
  if (ev.tiers.length === 1 && seats !== null) return `${seats} seats${ev.tiers[0]!.pricePaise ? " at" : ","} ${price(ev.tiers[0]!.pricePaise)}`;
  const list = [...ev.tiers].sort((a, b) => a.pricePaise - b.pricePaise).map((t) => `${t.name || "Ticket"} ${price(t.pricePaise)}`).join(", ");
  return seats === null ? list : `${list} · ${seats} seats in all`;
}

/** Phase mode of step 3: 2 to 5 phases in order, each with a price, a number of tickets and (all but the last)
 *  an optional end time. The next phase starts when one sells out or its end time passes, whichever comes first. */
function Phases({ ev, setTier, set, live }: {
  ev: EditorEvent; live: boolean;
  setTier: (i: number, patch: Partial<EditorTier>) => void;
  set: <K extends keyof EditorEvent>(k: K, v: EditorEvent[K]) => void;
}) {
  const last = ev.tiers.length - 1;
  return (
    <>
      <ol className="ed-rows ed-phases">
        {ev.tiers.map((t, i) => (
          <li key={t.id ?? `p-${i}`}>
            <b className="ed-pn">{i + 1}</b>
            <label className="field"><span>Name <Req /></span>
              <input value={t.name} onChange={(e) => setTier(i, { name: e.target.value })} maxLength={40} required placeholder={i === 0 ? "e.g. Early bird" : i === last ? "e.g. Final" : "e.g. Early bird 2"} /></label>
            <label className="field"><span>Price (₹) <Req /></span>
              <input type="number" min={0} max={100000} value={t.pricePaise / 100} onChange={(e) => setTier(i, { pricePaise: Math.round(Number(e.target.value) * 100) })} required /></label>
            <label className="field"><span>Seats <Req /></span>
              <input type="number" min={1} max={5000} value={t.quantity ?? ""} onChange={(e) => setTier(i, { quantity: Math.round(Number(e.target.value)) || undefined })} required /></label>
            {i < last
              ? <label className="field"><span>Until <small>(optional)</small></span>
                  <input type="datetime-local" value={t.endsAt ? toLocal(t.endsAt) : ""} onChange={(e) => setTier(i, { endsAt: e.target.value ? fromLocal(e.target.value) : undefined })} /></label>
              : <label className="field"><span>Until</span><input value="Booking closes" disabled readOnly /></label>}
            {t.booked ? <span className="ed-row-end ed-sold" title="Booked tickets cannot be removed">Booked</span>
              : ev.tiers.length > 2 && <button type="button" className="ed-row-end linkish" aria-label={`Remove phase ${i + 1}`} onClick={() => set("tiers", ev.tiers.filter((_, j) => j !== i))}>Remove</button>}
          </li>
        ))}
      </ol>
      {ev.tiers.length < 5 && <div><button type="button" className="btn ghost small" onClick={() => set("tiers", [...ev.tiers, { name: "", pricePaise: ev.tiers[last]!.pricePaise, note: "", quantity: 20 }])}>+ Add a phase</button></div>}
      <label className="ed-check"><input type="checkbox" checked={ev.phaseRollover} onChange={(e) => set("phaseRollover", e.target.checked)} />
        <span><b>Move unsold tickets to the next phase</b><small>If a phase&apos;s time ends before all its tickets sell, the rest are added to the next phase. Untick to drop them instead.</small></span></label>
      <p className="muted fine">The next phase starts when one sells out or its date passes, whichever comes first.</p>
      {live && <NextPhase event={ev.id!} />}
    </>
  );
}

/** Ends the phase on sale now, whatever its tickets or end time say, and opens the next one (all dates). */
function NextPhase({ event }: { event: string }) {
  const [state, action, pending] = useActionState<NextPhaseState>(nextPhase.bind(null, event), {});
  const [sure, setSure] = useState(false);
  return (
    <div className="ed-next">
      {!sure
        ? <button type="button" className="btn ghost small" onClick={() => setSure(true)}>Start next phase now</button>
        : <span className="ed-calloff">
            <span>End the current phase now for all dates? Guests will see the next price.</span>
            <button type="button" className="linkish bad" disabled={pending} onClick={() => { setSure(false); startTransition(() => action()); }}>
              {pending ? "Starting…" : "Yes, start it"}
            </button>
            <button type="button" className="linkish" onClick={() => setSure(false)}>Keep</button>
          </span>}
      {state.phase && !pending && <p className="ed-ok" role="status">{state.phase} is now on sale.</p>}
      {state.error && <p className="form-err" role="alert">{state.error}</p>}
      <small className="muted">Unsaved changes in this form are lost when you use this, so save first.</small>
    </div>
  );
}

/** Crops a picture to 4:5 (the poster shape), shrinks it to 1080 x 1350 and turns it into WebP under 1 MB. */
async function posterBlob(file: File): Promise<Blob> {
  const img = await createImageBitmap(file);
  const W = 1080, H = 1350;
  const scale = Math.max(W / img.width, H / img.height);
  const sw = W / scale, sh = H / scale;
  const canvas = document.createElement("canvas");
  canvas.width = W; canvas.height = H;
  canvas.getContext("2d")!.drawImage(img, (img.width - sw) / 2, (img.height - sh) / 2, sw, sh, 0, 0, W, H);
  img.close();
  for (const q of [0.85, 0.72, 0.6]) {
    const blob = await new Promise<Blob | null>((r) => canvas.toBlob(r, "image/webp", q));
    if (blob && blob.type === "image/webp" && blob.size <= 1024 * 1024) return blob;
  }
  throw new Error("too_big");
}

/** Photo poster: upload (cropped to 4:5 in the browser), replace or remove. Needs a saved event. */
function PosterUpload({ ev, onChange }: { ev: EditorEvent; onChange: (path: string) => void }) {
  const input = useRef<HTMLInputElement>(null);
  const [busy, setBusy] = useState<"" | "up" | "rm">("");
  const [err, setErr] = useState("");
  const url = posterPublicUrl(ev.posterPath ?? "");
  if (!ev.id) return <div className="field"><span>Poster photo</span><small className="muted">Save the event once, then you can add a poster photo here.</small></div>;

  async function upload(file: File) {
    setErr("");
    if (!file.type.startsWith("image/")) return setErr("Please pick a picture (JPG, PNG or WebP).");
    if (file.size > 20 * 1024 * 1024) return setErr("That picture is over 20 MB. Please pick a smaller one.");
    setBusy("up");
    try {
      const blob = await posterBlob(file);
      const path = `${ev.id}/${Date.now()}.webp`;
      const { error } = await supabaseBrowser().storage.from("posters").upload(path, blob, { contentType: "image/webp", cacheControl: "31536000" });
      if (error) throw error;
      const res = await setPoster(ev.id!, path);
      if (res.error) { await supabaseBrowser().storage.from("posters").remove([path]); setErr(res.error); }
      else onChange(path);
    } catch {
      setErr("Could not use that picture. Try a JPG or PNG photo.");
    } finally {
      setBusy("");
      if (input.current) input.current.value = "";
    }
  }

  async function remove() {
    setErr(""); setBusy("rm");
    const res = await setPoster(ev.id!, null);
    setBusy("");
    if (res.error) setErr(res.error); else onChange("");
  }

  return (
    <div className="field ed-poster"><span>Poster photo <small>(optional)</small></span>
      <div className="ed-poster-row">
        <div className="ed-poster-img poster">
          <PosterArt id={ev.id} title={ev.title || "Your event"} kind={ev.kind} colors={ev.colors} posterUrl={url} />
        </div>
        <div className="ed-poster-act">
          <input ref={input} type="file" accept="image/jpeg,image/png,image/webp" hidden onChange={(e) => e.target.files?.[0] && upload(e.target.files[0])} />
          <button type="button" className="btn ghost small" disabled={!!busy} onClick={() => input.current?.click()}>
            {busy === "up" ? "Uploading…" : url ? "Change photo" : "Upload a photo"}
          </button>
          {url && <button type="button" className="linkish" disabled={!!busy} onClick={remove}>{busy === "rm" ? "Removing…" : "Remove photo"}</button>}
          <small className="muted">A tall picture works best (4:5, like 1080 × 1350). We crop it to that shape. It shows on your event page and cards straight away, even before you save.</small>
          {err && <small className="form-err" role="alert">{err}</small>}
        </div>
      </div>
    </div>
  );
}

/** Red star after a field that must be filled in. */
function Req() {
  return <abbr className="req" title="Required" aria-label="required">*</abbr>;
}

/** One point per line. Kept as text while typing, so empty lines do not vanish under the cursor. */
function ListField({ label, items, onChange, placeholder }: { label: string; items: string[]; onChange: (v: string[]) => void; placeholder: string }) {
  const [text, setText] = useState(items.join("\n"));
  return (
    <label className="field"><span>{label}</span>
      <textarea rows={Math.min(8, Math.max(3, items.length + 1))} value={text} placeholder={placeholder}
        onChange={(e) => { setText(e.target.value); onChange(e.target.value.split("\n").map((s) => s.trim()).filter(Boolean)); }} />
    </label>
  );
}

/** Deletes the saved draft after a second tap (the database refuses if it ever had a booking). */
function DeleteDraft({ event }: { event: string }) {
  const [state, action, pending] = useActionState<SaveState>(deleteDraft.bind(null, event), {});
  const [sure, setSure] = useState(false);
  if (!sure) return <button type="button" className="linkish bad ed-del" onClick={() => setSure(true)}>Delete draft</button>;
  return (
    <span className="ed-calloff ed-del">
      <span>Delete this draft for good?</span>
      <button type="button" className="linkish bad" disabled={pending} onClick={() => startTransition(() => action())}>
        {pending ? "Deleting…" : "Yes, delete"}
      </button>
      <button type="button" className="linkish" onClick={() => setSure(false)}>Keep</button>
      {state.error && <small className="form-err">{state.error}</small>}
    </span>
  );
}

/** Calls off one saved date. Sends only the date id (built here, so the rest of the editor is not checked or saved). */
function CallOff({ session, event }: { session: string; event: string }) {
  const [state, action, pending] = useActionState<SaveState, FormData>(cancelDate.bind(null, event), {});
  const [sure, setSure] = useState(false);
  if (!sure) return <button type="button" className="linkish" onClick={() => setSure(true)}>Call off this date</button>;
  return (
    <span className="ed-calloff">
      <button type="button" className="linkish bad" disabled={pending}
        onClick={() => { const data = new FormData(); data.set("session", session); startTransition(() => action(data)); }}>
        {pending ? "Calling off…" : "Yes, call it off"}
      </button>
      <button type="button" className="linkish" onClick={() => setSure(false)}>Keep</button>
      {state.error && <small className="form-err">{state.error}</small>}
    </span>
  );
}
