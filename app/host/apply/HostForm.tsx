"use client";
import Link from "next/link";
import { useActionState, useEffect, useRef } from "react";
import { applyAsHost, saveHostDraft, type ApplyState } from "./actions";

/** askPhone: SMS is off, so the host types a mobile number for the owner to check by hand. */
export default function HostForm({ cities, cat, askPhone }: { cities: readonly string[]; cat?: string; askPhone?: boolean }) {
  const [state, action, pending] = useActionState<ApplyState, FormData>(applyAsHost, {});
  const timer = useRef<ReturnType<typeof setTimeout>>(undefined);
  useEffect(() => () => clearTimeout(timer.current), []);
  // Saves what is typed a moment after each change, so our team can help if someone leaves before finishing.
  const keep = (e: React.FormEvent<HTMLFormElement>) => {
    const form = e.currentTarget;
    clearTimeout(timer.current);
    timer.current = setTimeout(() => {
      const f = new FormData(form);
      const v = (k: string) => String(f.get(k) ?? "");
      if (!v("name").trim() && !v("phone").trim()) return;
      saveHostDraft({ name: v("name"), phone: v("phone"), city: v("city"), instagram: v("instagram"), about: v("about") }).catch(() => {});
    }, 1200);
  };
  return (
    <form action={action} onChange={keep} className="signin-step host-form">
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
      <p className="muted fine">We save what you type here as you go, so if you stop halfway our team can call to help you finish.</p>
      <button className="btn" disabled={pending}>{pending ? "Saving…" : "Create host profile"}</button>
      {state.error && <p className="form-err" role="alert">{state.error}</p>}
    </form>
  );
}
