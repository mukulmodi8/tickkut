"use client";
import Link from "next/link";
import { useActionState } from "react";
import { applyAsHost, type ApplyState } from "./actions";

export default function HostForm({ cities, cat }: { cities: readonly string[]; cat?: string }) {
  const [state, action, pending] = useActionState<ApplyState, FormData>(applyAsHost, {});
  return (
    <form action={action} className="signin-step host-form">
      <label className="field"><span>Host name (shown to guests)</span>
        <input name="name" maxLength={60} placeholder="e.g. Mitti Studio, or your own name" required /></label>
      <label className="field"><span>City</span>
        <select name="city" defaultValue={cities[0]}>{cities.map((c) => <option key={c}>{c}</option>)}</select></label>
      <label className="field"><span>About you (optional)</span>
        <textarea name="about" maxLength={1000} rows={4} placeholder={cat ? `What kind of ${cat} events will you host?` : "What do you host? A line or two is enough."} /></label>
      <label className="consent-row"><input type="checkbox" name="agree" required />
        <span>I agree to the <Link href="/policies/host-terms" target="_blank">host agreement</Link>.</span></label>
      <button className="btn" disabled={pending}>{pending ? "Saving…" : "Create host profile"}</button>
      {state.error && <p className="form-err" role="alert">{state.error}</p>}
    </form>
  );
}
