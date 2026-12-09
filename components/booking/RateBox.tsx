"use client";
import { startTransition, useActionState, useEffect, useState } from "react";
import { rateBooking } from "@/lib/actions/booking";
import type { MyRating } from "@/lib/bookings";
import { SITE } from "@/lib/site";

const SAY = ["", "Poor", "Not great", "OK", "Good", "Loved it"];

/** "How was it?" on My bookings: 1 to 5 stars, up to 4 quick tags and a short review. Shows the guest's rating once given. */
export default function RateBox({ booking, title, host, rating }: { booking: string; title: string; host: string; rating: MyRating | null }) {
  const [state, action, pending] = useActionState(rateBooking, {});
  const [editing, setEditing] = useState(!rating);
  const [stars, setStars] = useState(rating?.stars ?? 0);
  const [tags, setTags] = useState<string[]>(rating?.tags ?? []);
  useEffect(() => { if (state.saved) setEditing(false); }, [state]);

  if (!editing) {
    return (
      <div className="rate-box rate-done" id={`rate-${booking}`}>
        <span><b>{title}</b><small>{state.saved ? "Thanks! Your rating is saved." : "Your rating"}</small></span>
        <span className="rate-stars-show" aria-label={`${stars} out of 5 stars`}>{"★".repeat(stars)}<i>{"★".repeat(5 - stars)}</i></span>
        <button type="button" className="linkish" onClick={() => setEditing(true)}>Change</button>
      </div>
    );
  }

  return (
    // onSubmit sends the form ourselves, so React does not clear the stars and review when the database says no
    <form className="rate-box" id={`rate-${booking}`} action={action}
      onSubmit={(e) => { e.preventDefault(); const data = new FormData(e.currentTarget); startTransition(() => action(data)); }}>
      <input type="hidden" name="booking" value={booking} />
      <p className="rate-q"><b>How was {title}?</b><small>by {host} · seen only as your first name and initial</small></p>
      <fieldset className="rate-stars">
        <legend className="sr-only">Stars</legend>
        {[1, 2, 3, 4, 5].map((n) => (
          <label key={n} className={n <= stars ? "on" : ""} title={SAY[n]}>
            <input type="radio" name="stars" value={n} checked={stars === n} onChange={() => setStars(n)} required />
            <span aria-hidden="true">★</span><span className="sr-only">{n} {n === 1 ? "star" : "stars"}, {SAY[n]}</span>
          </label>
        ))}
        <small className="muted">{SAY[stars]}</small>
      </fieldset>
      <div className="rate-tags" role="group" aria-label="What stood out (up to 4)">
        {SITE.ratingTags.map((t) => {
          const on = tags.includes(t);
          return (
            <label key={t} className={`chip${on ? " on" : ""}`}>
              <input type="checkbox" name="tags" value={t} checked={on} disabled={!on && tags.length >= 4}
                onChange={() => setTags((x) => (on ? x.filter((y) => y !== t) : [...x, t]))} />{t}
            </label>
          );
        })}
      </div>
      <label className="field"><span>A few words <small>(optional, shown on the host&apos;s page)</small></span>
        <textarea name="review" rows={3} maxLength={500} defaultValue={rating?.review ?? ""} placeholder="What did you like? What could be better?" /></label>
      {state.error && <p className="form-err" role="alert">{state.error}</p>}
      <div className="rate-acts">
        <button className="btn" disabled={pending || !stars}>{pending ? "Saving…" : rating ? "Save changes" : "Send rating"}</button>
        {(rating || state.saved) && <button type="button" className="btn ghost" onClick={() => setEditing(false)}>Cancel</button>}
      </div>
    </form>
  );
}
