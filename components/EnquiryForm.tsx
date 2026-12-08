"use client";
import { useActionState } from "react";
import { submitEnquiry } from "@/lib/actions/enquiry";
import { ENQUIRY_CONSENT } from "@/lib/site";

/** "List your events in <city>": a short form that goes straight to Tickkut (saved in the database, no email app needed). */
export default function EnquiryForm({ city }: { city: string }) {
  const [state, action, pending] = useActionState(submitEnquiry, {});
  if (state.ok) {
    return (
      <p className="booked-banner enq-done" role="status">
        Thank you! We got your enquiry for <b>{city}</b> and will get back to you soon.
      </p>
    );
  }
  return (
    <form className="enq" action={action}>
      <input type="hidden" name="city" value={city} />
      <input className="enq-trap" name="website" tabIndex={-1} autoComplete="off" aria-hidden="true" />
      <label className="field">Your name<input name="name" required minLength={2} maxLength={60} autoComplete="name" /></label>
      <label className="field">What do you host?<input name="what" required minLength={2} maxLength={120} placeholder="e.g. pottery workshops, open mics" /></label>
      <div className="enq-two">
        <label className="field">Mobile number<input name="phone" type="tel" inputMode="numeric" maxLength={16} placeholder="10 digits"
          title="Your 10-digit mobile number" autoComplete="tel-national" required /></label>
        <label className="field">Email<input name="email" type="email" maxLength={120} placeholder="optional" autoComplete="email" /></label>
      </div>
      <label className="field">Tell us about your plan<textarea name="message" rows={3} minLength={2} maxLength={500} required
        placeholder="e.g. A weekend pottery class for 15 people, starting in January. I'd like to sell tickets on Tickkut." /></label>
      {state.error && <p className="book-error" role="alert">{state.error}</p>}
      <button type="submit" className="btn block" disabled={pending}>{pending ? "Sending…" : "Send enquiry"}</button>
      <p className="enq-note">{ENQUIRY_CONSENT}</p>
    </form>
  );
}
