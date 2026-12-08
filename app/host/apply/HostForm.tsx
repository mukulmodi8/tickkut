"use client";
import Link from "next/link";
import { useActionState } from "react";
import { applyAsHost, type ApplyState } from "./actions";

/** askPhone: SMS is off, so the host types a mobile number for the owner to check by hand. */
export default function HostForm({ cities, cat, askPhone }: { cities: readonly string[]; cat?: string; askPhone?: boolean }) {
  const [state, action, pending] = useActionState<ApplyState, FormData>(applyAsHost, {});
  return (
    <form action={action} className="signin-step host-form">
      <label className="field"><span>Host name (shown to guests)</span>
        <input name="name" maxLength={60} placeholder="e.g. Mitti Studio, or your own name" required /></label>
      {askPhone && (
        <label className="field"><span>Mobile number (only Tickkut sees it)</span>
          <span className="phone-in"><b>+91</b><input name="phone" inputMode="numeric" autoComplete="tel-national" pattern="[6-9][0-9]{9}"
            maxLength={10} placeholder="98XXXXXXXX" title="Your 10-digit mobile number" required /></span></label>
      )}
      <label className="field"><span>City</span>
        <select name="city" defaultValue={cities[0]}>{cities.map((c) => <option key={c}>{c}</option>)}</select></label>
      <label className="field"><span>Instagram (optional, shown on your events)</span>
        <span className="phone-in"><b>@</b><input name="instagram" maxLength={80} autoComplete="off" autoCapitalize="none" spellCheck={false}
          placeholder="your.instagram" /></span></label>
      <label className="field"><span>About you (optional)</span>
        <textarea name="about" maxLength={1000} rows={4} placeholder={cat ? `What kind of ${cat} events will you host?` : "What do you host? A line or two is enough."} /></label>
      <label className="consent-row"><input type="checkbox" name="agree" required />
        <span>I am 18 or older and I agree to the <Link href="/policies/host-terms" target="_blank">host agreement</Link>.</span></label>
      <button className="btn" disabled={pending}>{pending ? "Saving…" : "Create host profile"}</button>
      {state.error && <p className="form-err" role="alert">{state.error}</p>}
    </form>
  );
}
