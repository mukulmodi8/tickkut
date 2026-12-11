"use client";
import Link from "next/link";
import { startTransition, useActionState, useEffect, useRef, useState } from "react";
import { PosterArt } from "@/components/Poster";
import { cancelDate, deleteDraft, nextPhase, saveEvent, setPoster, type NextPhaseState, type SaveState } from "@/lib/actions/host";
import { posterPublicUrl } from "@/lib/poster";
import { supabaseBrowser } from "@/lib/supabase/browser";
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

export default function EventEditor({ initial, cats, hostCity, saved }: { initial: EditorEvent; cats: Cat[]; hostCity: string; saved?: boolean }) {
  const [ev, setEv] = useState<EditorEvent>(initial);
  const [invite, setInvite] = useState<string | null>(null);   // null = keep the current code
  // duration is saved in minutes; the host can type it in hours or minutes (hours when it is a whole or half hour)
  const [blankSpots, setBlankSpots] = useState(20); // spots typed in the empty date row before a date is picked
  const [durUnit, setDurUnit] = useState<"hours" | "minutes">(initial.durationMin % 30 === 0 ? "hours" : "minutes");
  const [askQs, setAskQs] = useState(initial.guestQuestions.length > 0);
  const [state, action, pending] = useActionState<SaveState, FormData>(saveEvent, saved ? { saved: true } : {});
  const [status, setStatus] = useState<EventStatus>(initial.status === "published" || initial.status === "coming_soon" ? initial.status : "draft");
  const set = <K extends keyof EditorEvent>(k: K, v: EditorEvent[K]) => setEv((e) => ({ ...e, [k]: v }));
  const isNew = !ev.id;
  const phased = ev.ticketMode === "phases";
  // in phase mode every date has as many spots as all the phases together
  const phaseTotal = ev.tiers.reduce((n, t) => n + (t.quantity ?? 0), 0);
  const myCats = cats.filter((c) => c.kind === ev.kind);
  // Workshop or local event is fixed once the event has left draft (the database refuses the change too: kind_locked).
  const kindLocked = Boolean(ev.id) && initial.status !== "draft";

  // keep the form in step with what the server saved (sold counts, new ids) after a save
  useEffect(() => { setEv(initial); setInvite(null); }, [initial]);

  const payload = JSON.stringify({
    id: ev.id, title: ev.title, tagline: ev.tagline, about: ev.about, kind: ev.kind, category: ev.category,
    area: ev.area, venue_name: ev.venueName, venue_is_private: ev.venueIsPrivate, full_address: ev.fullAddress, map_link: ev.mapLink,
    colors: ev.colors, duration_min: ev.durationMin, language: ev.language, age_limit: ev.ageLimit,
    learn: ev.learn, included: ev.included, status, privacy: ev.privacy, max_per_booking: ev.maxPerBooking, late_booking_min: ev.lateBookingMin, late_booking_was: initial.lateBookingMin,
    guest_questions: askQs ? ev.guestQuestions.map((q) => (q.kind === "text" && q.max !== undefined ? { ...q, max: Math.min(200, Math.max(10, q.max || 80)) } : q)) : [], announce_text: ev.announceText,
    sessions: ev.sessions.filter((s) => !s.cancelled).map((s) => ({ id: s.id, starts_at: s.startsAt, capacity: phased ? Math.max(1, phaseTotal) : s.capacity })),
    // ticket types are saved cheapest first (phases keep the host's order: it is the order they go on sale)
    tiers: (phased ? ev.tiers : [...ev.tiers].sort((a, b) => a.pricePaise - b.pricePaise)).map((t, i) => ({ id: t.id, name: t.name, price_paise: t.pricePaise, note: t.note,
      ...(phased ? { quantity: t.quantity ?? 0, ends_at: i < ev.tiers.length - 1 ? t.endsAt ?? "" : "" } : {}) })),
    ticket_mode: ev.ticketMode, phase_rollover: ev.phaseRollover,
    ...(invite !== null ? { invite_code: invite } : {}),
  });

  const setSession = (i: number, patch: Partial<EditorSession>) => set("sessions", ev.sessions.map((s, j) => (j === i ? { ...s, ...patch } : s)));
  const setTier = (i: number, patch: Partial<EditorTier>) => set("tiers", ev.tiers.map((t, j) => (j === i ? { ...t, ...patch } : t)));
  const setQ = (i: number, patch: Partial<GuestQuestion>) => set("guestQuestions", ev.guestQuestions.map((q, j) => (j === i ? { ...q, ...patch } : q)));

  return (
    <form action={action} className="ed">
      <input type="hidden" name="event" value={payload} />
      <p className="ed-legend"><Req /> Required. Everything else is optional; you can save a draft and fill it in later.</p>

      <section className="panel ed-sec">
        <h2><i>1</i> The basics</h2>
        <p className="ed-kind-q">What are you hosting? <Req /></p>
        <div className="ed-seg ed-kind" role="radiogroup" aria-label="What are you hosting?">
          {(["workshop", "event"] as const).map((k) => (
            <button type="button" key={k} role="radio" aria-checked={ev.kind === k} disabled={kindLocked && ev.kind !== k}
              onClick={() => setEv((e) => ({ ...e, kind: k, category: cats.find((c) => c.kind === k && c.name === e.category) ? e.category : "" }))}>
              <span className="ed-kind-ic" aria-hidden="true">{k === "workshop" ? "🎓" : "📍"}</span>
              <span>{k === "workshop" ? "Workshop" : "Local event"}<small>{k === "workshop" ? "People learn something" : "Meetups, walks, parties"}</small></span>
              <span className="ed-kind-tick" aria-hidden="true">{ev.kind === k ? "✓" : ""}</span>
            </button>
          ))}
        </div>
        {kindLocked && <p className="muted fine">This is fixed now that the event is live. To change it, <a className="hostlink" href="/policies/contact">write to us</a>.</p>}
        <label className="field"><span>Event name <Req /></span>
          <input value={ev.title} onChange={(e) => set("title", e.target.value)} maxLength={90} required placeholder="e.g. Wheel Pottery for Beginners" /></label>
        <label className="field"><span>One short line <small>(optional, shown on the card)</small></span>
          <input value={ev.tagline} onChange={(e) => set("tagline", e.target.value)} maxLength={140} placeholder="Get your hands muddy, take home a bowl." /></label>
        <label className="field"><span>Category <Req /></span>
          <select value={ev.category} onChange={(e) => set("category", e.target.value)} required>
            <option value="" disabled>Pick one</option>
            {myCats.map((c) => <option key={c.name} value={c.name}>{c.icon} {c.name}</option>)}
          </select></label>
        <label className="field"><span>About the event</span>
          <textarea value={ev.about} onChange={(e) => set("about", e.target.value)} rows={5} maxLength={4000} placeholder="What happens, who it is for, what to bring." /></label>
      </section>

      <section className="panel ed-sec">
        <h2><i>2</i> Where</h2>
        <div className="ed-two">
          <label className="field"><span>Area in {hostCity} <Req /></span>
            <input value={ev.area} onChange={(e) => set("area", e.target.value)} maxLength={60} required placeholder="e.g. Napier Town" /></label>
          <label className="field"><span>Venue name <small>(optional)</small></span>
            <input value={ev.venueName} onChange={(e) => set("venueName", e.target.value)} maxLength={80} placeholder="e.g. Mitti Studio" /></label>
        </div>
        <label className="field"><span>Full address <small>(for guests&apos; tickets)</small></span>
          <input value={ev.fullAddress} onChange={(e) => set("fullAddress", e.target.value)} maxLength={300} placeholder="House / shop number, street, landmark" /></label>
        <label className="field"><span>Google Maps link <small>(optional)</small></span>
          <input value={ev.mapLink} onChange={(e) => set("mapLink", e.target.value)} maxLength={300} inputMode="url" placeholder="https://maps.app.goo.gl/…" /></label>
        <label className="ed-check"><input type="checkbox" checked={ev.venueIsPrivate} onChange={(e) => set("venueIsPrivate", e.target.checked)} />
          <span><b>It&apos;s a home or private place</b><small>Guests see only the area until they have booked. The full address shows on their ticket.</small></span></label>
      </section>

      <section className="panel ed-sec">
        <h2><i>3</i> Date and spots <small>(needed to put it on sale)</small></h2>
        <ul className="ed-rows">
          {ev.sessions.map((s, i) => (
            <li key={s.id ?? `new-${i}`} className={s.cancelled ? "off" : ""}>
              <label className="field"><span>Date and time <Req /></span>
                <input type="datetime-local" value={toLocal(s.startsAt)} min={s.id ? undefined : nowLocal()} disabled={s.cancelled || (s.id ? new Date(s.startsAt) < new Date() : false)}
                  onChange={(e) => setSession(i, { startsAt: fromLocal(e.target.value) })} required /></label>
              <label className="field ed-num"><span>Spots <Req /></span>
                <input type="number" min={Math.max(1, s.sold ?? 0)} max={5000} value={phased ? phaseTotal : s.capacity} disabled={s.cancelled || phased}
                  title={phased ? "Set by the phases in Tickets" : undefined}
                  onChange={(e) => setSession(i, { capacity: Number(e.target.value) })} required /></label>
              <div className="ed-row-end">
                {s.cancelled ? <span className="hd-status off">Called off</span>
                  : s.booked ? <><span className="ed-sold">{s.sold} booked</span><CallOff session={s.id!} event={ev.id!} /></>
                  : <button type="button" className="linkish" onClick={() => set("sessions", ev.sessions.filter((_, j) => j !== i))}>Remove</button>}
              </div>
            </li>
          ))}
          {!ev.sessions.some((s) => !s.cancelled) && (
            // no date yet: an empty row to type into (a draft can be saved without it)
            <li key={`new-${ev.sessions.length}`}> {/* same key as the row it turns into, so typing keeps focus */}
              <label className="field"><span>Date and time <Req /></span>
                <input type="datetime-local" value="" min={nowLocal()}
                  onChange={(e) => e.target.value && set("sessions", [...ev.sessions, { startsAt: fromLocal(e.target.value), capacity: blankSpots }])} /></label>
              <label className="field ed-num"><span>Spots <Req /></span>
                <input type="number" min={1} max={5000} value={phased ? phaseTotal : blankSpots} disabled={phased} onChange={(e) => setBlankSpots(Number(e.target.value))} /></label>
              <div className="ed-row-end" />
            </li>
          )}
        </ul>
        {!ev.sessions.some((s) => !s.cancelled) && <p className="muted fine">Type the date and time of your event. You can save a draft without it.</p>}
        {phased && <p className="muted fine">Spots are the total of your phases (set in Tickets below).</p>}
        <div className="ed-two ed-gap">
          <label className="field"><span>How long <Req /></span>
            <span className="ed-dur">
              {durUnit === "hours"
                ? <input type="number" min={0.5} max={24} step={0.5} value={ev.durationMin / 60} onChange={(e) => set("durationMin", Math.round(Number(e.target.value) * 60))} required />
                : <input type="number" min={15} max={1440} step={15} value={ev.durationMin} onChange={(e) => set("durationMin", Number(e.target.value))} required />}
              <select value={durUnit} aria-label="Hours or minutes" onChange={(e) => {
                const u = e.target.value as "hours" | "minutes";
                // switching to hours rounds to the nearest half hour, so the box never shows 1.25
                if (u === "hours") set("durationMin", Math.min(1440, Math.max(30, Math.round(ev.durationMin / 30) * 30)));
                setDurUnit(u);
              }}>
                <option value="hours">hours</option>
                <option value="minutes">minutes</option>
              </select>
            </span></label>
          <label className="field"><span>Most tickets in one booking <Req /></span>
            <input type="number" min={1} max={20} value={ev.maxPerBooking} onChange={(e) => set("maxPerBooking", Number(e.target.value))} /></label>
          <label className="field"><span>Online booking closes</span>
            <select value={ev.lateBookingMin} onChange={(e) => set("lateBookingMin", Number(e.target.value))}>
              <option value={0}>When it starts</option>
              <option value={15}>15 minutes after it starts</option>
              <option value={30}>30 minutes after it starts</option>
              <option value={60}>1 hour after it starts</option>
            </select></label>
        </div>
        {ev.lateBookingMin > 0 && <p className="muted fine">Latecomers can scan your QR poster at the door and book on their phone until then, and you check them in as usual.</p>}
      </section>

      <section className="panel ed-sec">
        <h2><i>4</i> Tickets <small>(at least one)</small></h2>
        <div className="ed-seg" role="radiogroup" aria-label="How tickets are sold">
          <button type="button" role="radio" aria-checked={!phased} onClick={() => set("ticketMode", "types")}>Ticket types<small>One or more tickets on sale at the same time</small></button>
          <button type="button" role="radio" aria-checked={phased} onClick={() => setEv((e) => ({
            ...e, ticketMode: "phases",
            // start from three phases the first time, keeping what the host typed
            tiers: e.tiers.length >= 2 ? e.tiers.map((t) => ({ ...t, quantity: t.quantity ?? 20 })) : [
              { ...e.tiers[0], name: e.tiers[0]?.name && e.tiers[0].name !== "Entry" ? e.tiers[0].name : "Early bird", pricePaise: e.tiers[0]?.pricePaise ?? 0, note: e.tiers[0]?.note ?? "", quantity: e.tiers[0]?.quantity ?? 40 },
              { name: "Early bird 2", pricePaise: 0, note: "", quantity: 30 },
              { name: "Final", pricePaise: 0, note: "", quantity: 30 },
            ],
          }))}>Sell in phases<small>Early bird first; the price goes up when a phase sells out or its time ends</small></button>
        </div>
        {phased ? <Phases ev={ev} setTier={setTier} set={set} total={phaseTotal} live={!!ev.id && initial.ticketMode === "phases" && initial.status === "published"} /> : <>
        <ul className="ed-rows">
          {ev.tiers.map((t, i) => (
            <li key={t.id ?? `t-${i}`}>
              <label className="field"><span>Ticket name <Req /></span>
                <input value={t.name} onChange={(e) => setTier(i, { name: e.target.value })} maxLength={40} required placeholder="e.g. Single seat" /></label>
              <label className="field ed-num"><span>Price (₹) <Req /></span>
                <input type="number" min={0} max={100000} value={t.pricePaise / 100} onChange={(e) => setTier(i, { pricePaise: Math.round(Number(e.target.value) * 100) })} required /></label>
              <label className="field"><span>Note <small>(optional)</small></span>
                <input value={t.note} onChange={(e) => setTier(i, { note: e.target.value })} maxLength={80} placeholder="e.g. Clay and tools included" /></label>
              <div className="ed-row-end">
                {t.booked ? <span className="ed-sold" title="Booked tickets cannot be removed">Booked</span>
                  : ev.tiers.length > 1 && <button type="button" className="linkish" onClick={() => set("tiers", ev.tiers.filter((_, j) => j !== i))}>Remove</button>}
              </div>
            </li>
          ))}
        </ul>
        {ev.tiers.length < 10 && <button type="button" className="btn ghost small" onClick={() => set("tiers", [...ev.tiers, { name: "", pricePaise: 0, note: "" }])}>+ Add a ticket type</button>}
        </>}
        <p className="muted fine">Tickets are shown to guests from the lowest price to the highest. Price 0 makes the ticket free. Guests pay a small convenience fee on paid tickets; you get your full price (see the host agreement).</p>
      </section>

      <section className="panel ed-sec">
        <h2><i>5</i> Details <small>(optional)</small></h2>
        <div className="ed-two">
          <label className="field"><span>Language</span>
            <input value={ev.language} onChange={(e) => set("language", e.target.value)} maxLength={40} placeholder="Hindi, English" /></label>
          <label className="field"><span>Age</span>
            <input value={ev.ageLimit} onChange={(e) => set("ageLimit", e.target.value)} maxLength={40} placeholder="All ages / 18+" /></label>
        </div>
        <ListField label={ev.kind === "workshop" ? "What you'll learn" : "What you'll do"} items={ev.learn} onChange={(v) => set("learn", v)} placeholder="One point per line" />
        <ListField label="What's included" items={ev.included} onChange={(v) => set("included", v)} placeholder="e.g. Tea and snacks" />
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
      </section>

      <section className="panel ed-sec">
        <h2><i>6</i> Who can see it</h2>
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
      </section>

      <section className="panel ed-sec">
        <h2><i>7</i> Questions for guests <small>(optional)</small></h2>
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
      </section>

      <section className="panel ed-sec ed-publish">
        <h2><i>8</i> Ready?</h2>
        <div className="ed-seg three" role="radiogroup" aria-label="Status">
          <button type="button" role="radio" aria-checked={status === "draft"} onClick={() => setStatus("draft")}>Draft<small>Only you can see it</small></button>
          <button type="button" role="radio" aria-checked={status === "coming_soon"} onClick={() => setStatus("coming_soon")}>Coming soon<small>Shown with &quot;Dates announced soon&quot;; people tap Interested</small></button>
          <button type="button" role="radio" aria-checked={status === "published"} onClick={() => setStatus("published")}>On sale<small>Guests can book</small></button>
        </div>
        {status === "coming_soon" && (
          <label className="field"><span>When will dates be out? <Req /></span>
            <input value={ev.announceText} onChange={(e) => set("announceText", e.target.value)} maxLength={60} placeholder="e.g. in January" /></label>
        )}
        {state.error && <p className="form-err" role="alert">{state.error}</p>}
        {state.saved && !pending && <p className="ed-ok" role="status">Saved.{status !== "published" && " Use Preview below to see it as guests will, before you put it on sale."}</p>}
        {isNew && <p className="muted fine">Save once to preview how guests will see it.</p>}
        <div className="ed-bar">
          <button className="btn" disabled={pending}>{pending ? "Saving…" : isNew ? "Save event" : "Save changes"}</button>
          <Link className="btn ghost" href="/host">Back to dashboard</Link>
          {ev.id && <Link className="hostlink" href={`/host/events/${ev.id}/preview`} target="_blank" title="Shows the last saved version">Preview</Link>}
          {ev.id && initial.status === "draft" && <DeleteDraft event={ev.id} />}
          {ev.id && initial.status !== "draft" && <Link className="hostlink" href={ev.privacy === "public" ? `/events/${ev.slug}` : `/e/${ev.code}`} target="_blank">View page</Link>}
        </div>
      </section>
    </form>
  );
}

/** Phase mode of the Tickets section: 2 to 5 phases in order, each with a price, a number of tickets and (all but the last)
 *  an optional end time. The next phase starts when one sells out or its end time passes, whichever comes first. */
function Phases({ ev, setTier, set, total, live }: {
  ev: EditorEvent; total: number; live: boolean;
  setTier: (i: number, patch: Partial<EditorTier>) => void;
  set: <K extends keyof EditorEvent>(k: K, v: EditorEvent[K]) => void;
}) {
  const last = ev.tiers.length - 1;
  return (
    <>
      <ol className="ed-rows ed-phases">
        {ev.tiers.map((t, i) => (
          <li key={t.id ?? `p-${i}`}>
            <label className="field"><span>Phase {i + 1} name <Req /></span>
              <input value={t.name} onChange={(e) => setTier(i, { name: e.target.value })} maxLength={40} required placeholder={i === 0 ? "e.g. Early bird" : i === last ? "e.g. Final" : "e.g. Early bird 2"} /></label>
            <label className="field ed-num"><span>Price (₹) <Req /></span>
              <input type="number" min={0} max={100000} value={t.pricePaise / 100} onChange={(e) => setTier(i, { pricePaise: Math.round(Number(e.target.value) * 100) })} required /></label>
            <label className="field ed-num"><span>Tickets <Req /></span>
              <input type="number" min={1} max={5000} value={t.quantity ?? ""} onChange={(e) => setTier(i, { quantity: Math.round(Number(e.target.value)) || undefined })} required /></label>
            {i < last
              ? <label className="field"><span>Ends at <small>(optional)</small></span>
                  <input type="datetime-local" value={t.endsAt ? toLocal(t.endsAt) : ""} onChange={(e) => setTier(i, { endsAt: e.target.value ? fromLocal(e.target.value) : undefined })} /></label>
              : <div className="field"><span>Ends</span><small className="muted">When booking closes</small></div>}
            <div className="ed-row-end">
              {t.booked ? <span className="ed-sold" title="Booked tickets cannot be removed">Booked</span>
                : ev.tiers.length > 2 && <button type="button" className="linkish" onClick={() => set("tiers", ev.tiers.filter((_, j) => j !== i))}>Remove</button>}
            </div>
          </li>
        ))}
      </ol>
      {ev.tiers.length < 5 && <button type="button" className="btn ghost small" onClick={() => set("tiers", [...ev.tiers, { name: "", pricePaise: 0, note: "", quantity: 20 }])}>+ Add a phase</button>}
      <label className="ed-check"><input type="checkbox" checked={ev.phaseRollover} onChange={(e) => set("phaseRollover", e.target.checked)} />
        <span><b>Move unsold tickets to the next phase</b><small>If a phase&apos;s time ends before all its tickets sell, the rest are added to the next phase. Untick to drop them instead.</small></span></label>
      <p className="muted fine">
        {total} tickets in all. Guests see one price at a time: the next phase starts as soon as a phase sells out, or at its end time,
        whichever comes first, with a countdown on your event page.
      </p>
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
