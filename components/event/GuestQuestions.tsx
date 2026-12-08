"use client";
import { useState } from "react";
import type { GuestQuestion } from "@/lib/types";

const OTHER = "Other";
const optionsOf = (q: GuestQuestion) => (q.kind === "yes_no" ? ["Yes", "No"] : [...(q.choices ?? []), ...(q.other ? [OTHER] : [])]);

function PickOne({ q }: { q: GuestQuestion }) {
  const [picked, setPicked] = useState("");
  const id = `gq-${q.id}`;
  const opts = optionsOf(q);
  return (
    <div className="gq-row" role="radiogroup" aria-labelledby={`${id}-l`}>
      <span id={`${id}-l`} className="gq-label">{q.label}{!q.required && <small> (optional)</small>}</span>
      <div className="gq-opts">
        {opts.map((o) => (
          <label key={o}><input type="radio" name={id} value={o} required={q.required} onChange={() => setPicked(o)} /> {o}</label>
        ))}
      </div>
      {q.other && picked === OTHER && (
        <input className="gq-other" name={`${id}-other`} type="text" maxLength={60} required={q.required}
          placeholder="Type your answer" aria-label={`${q.label}: other`} autoFocus />
      )}
    </div>
  );
}

/** Tick any of the host's options. "Must tick at least one" is checked here before sending, and again by the database. */
function TickAny({ q }: { q: GuestQuestion }) {
  const [picked, setPicked] = useState<string[]>([]);
  const id = `gq-${q.id}`;
  const opts = optionsOf(q);
  const toggle = (o: string, on: boolean) => setPicked((p) => (on ? [...p, o] : p.filter((x) => x !== o)));
  return (
    <div className="gq-row" role="group" aria-labelledby={`${id}-l`}>
      <span id={`${id}-l`} className="gq-label">{q.label}{q.required ? <small> (tick at least one)</small> : <small> (optional, tick any)</small>}</span>
      <div className="gq-opts gq-ticks">
        {opts.map((o, i) => (
          <label key={o}><input type="checkbox" name={id} value={o} onChange={(e) => toggle(o, e.target.checked)}
            required={q.required && picked.length === 0 && i === 0} /> {o}</label>
        ))}
      </div>
      <input type="hidden" name={`kind-${q.id}`} value="multi" />
      {q.other && picked.includes(OTHER) && (
        <input className="gq-other" name={`${id}-other`} type="text" maxLength={60} required
          placeholder="Type your answer" aria-label={`${q.label}: other`} autoFocus />
      )}
    </div>
  );
}

/** The host's optional questions, shown in the booking box only when the host added some.
 *  Questions first, then any rules the guest must agree to.
 *  Field names: gq-<id> (and gq-<id>-other for "Other"); lib/actions/booking.ts reads them and the database checks them. */
/** The host's questions. When the guest can book (ask), every event also asks first whether they have been to this host's events
 *  before, then the guest's mobile number, so the host can always reach their guests. An SMS-checked number on the account is
 *  shown locked (the booking uses it); otherwise the guest types one, filled in from their last booking. */
export default function GuestQuestions({ questions, host, ask, phone }: { questions: GuestQuestion[]; host: string; ask?: boolean; phone?: { verified: string | null; saved: string | null } }) {
  if (!questions.length && !ask) return null;
  const asks = questions.filter((q) => q.kind !== "agree");
  const rules = questions.filter((q) => q.kind === "agree");
  return (
    <fieldset className="gq">
      <legend>{asks.length || ask ? "A few questions from the host" : "Before you book"}</legend>
      {ask && (
        <div className="gq-row" role="radiogroup" aria-labelledby="gq-been-l">
          <span id="gq-been-l" className="gq-label">Have you ever attended {host}&apos;s event before?</span>
          <div className="gq-opts">
            <label><input type="radio" name="been_before" value="yes" required /> Yes</label>
            <label><input type="radio" name="been_before" value="no" required /> No, first time</label>
          </div>
        </div>
      )}
      {ask && phone && (
        <label className="gq-row" htmlFor="gq-phone">
          <span className="gq-label">Your mobile number <small>(so {host} can reach you about this event)</small></span>
          <span className="book-phone-in"><i>+91</i>{phone.verified
            ? <input id="gq-phone" type="tel" value={phone.verified.replace(/^\+91/, "")} readOnly aria-describedby="gq-phone-note" />
            : <input id="gq-phone" name="phone" type="tel" inputMode="numeric" autoComplete="tel-national" required
                maxLength={15} placeholder="98765 43210" defaultValue={phone.saved?.replace(/^\+91/, "") ?? ""} />}</span>
          {phone.verified && <small id="gq-phone-note" className="muted">The number on your account.</small>}
        </label>
      )}
      {asks.map((q) => {
        if (q.kind === "yes_no" || q.kind === "choice") return <PickOne key={q.id} q={q} />;
        if (q.kind === "multi") return <TickAny key={q.id} q={q} />;
        const id = `gq-${q.id}`;
        if (q.kind === "long") return (
          <label className="gq-row" key={q.id} htmlFor={id}>
            <span className="gq-label">{q.label}{!q.required && <small> (optional)</small>}</span>
            <textarea id={id} name={id} rows={4} maxLength={1000} required={q.required} />
          </label>
        );
        return (
          <label className="gq-row" key={q.id} htmlFor={id}>
            <span className="gq-label">{q.label}{!q.required && <small> (optional)</small>}</span>
            <input id={id} name={id} type={q.kind === "number" ? "number" : "text"} inputMode={q.kind === "number" ? "numeric" : undefined}
              min={q.kind === "number" ? 1 : undefined} maxLength={q.kind === "text" ? (q.max ?? 80) : undefined} required={q.required} />
          </label>
        );
      })}
      {rules.map((q) => (
        <label className="gq-agree" key={q.id}>
          <input type="checkbox" name={`gq-${q.id}`} required /> <span>{q.label}</span>
          <input type="hidden" name={`kind-${q.id}`} value="agree" />
        </label>
      ))}
      {(asks.length > 0 || ask) && <p className="gq-note">Your answers go only to {host}, and are deleted 90 days after the event.</p>}
    </fieldset>
  );
}
