"use client";
import { useRouter } from "next/navigation";
import { useState } from "react";
import { supabaseBrowser } from "@/lib/supabase/browser";

/** Add (or change) a mobile number on the account, confirmed with an SMS code. Hosts need this; guests may add it for SMS updates. */
export default function AddPhone({ label = "Add your mobile number" }: { label?: string }) {
  const router = useRouter();
  const [phone, setPhone] = useState("");
  const [code, setCode] = useState("");
  const [sent, setSent] = useState(false);
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState("");
  const supabase = supabaseBrowser();

  async function send(e: React.FormEvent) {
    e.preventDefault();
    if (!/^[6-9]\d{9}$/.test(phone)) return setMsg("Enter your 10-digit mobile number.");
    setBusy(true); setMsg("");
    const { error } = await supabase.auth.updateUser({ phone: `+91${phone}` });
    setBusy(false);
    if (error) return setMsg(/already|registered|exists/i.test(error.message) ? "This number is already used by another Tickkut account." : "Could not send the code. Please try again.");
    setSent(true);
  }

  async function verify(e: React.FormEvent) {
    e.preventDefault();
    setBusy(true); setMsg("");
    const { error } = await supabase.auth.verifyOtp({ phone: `+91${phone}`, token: code, type: "phone_change" });
    setBusy(false);
    if (error) return setMsg("That code is not right, or it has expired.");
    router.refresh();
  }

  return sent ? (
    <form onSubmit={verify} className="signin-step">
      <p className="muted">We sent a 6-digit code to <b>+91 {phone}</b>.</p>
      <label className="field"><span>Code</span>
        <input value={code} onChange={(e) => setCode(e.target.value.replace(/\D/g, "").slice(0, 6))} inputMode="numeric" autoComplete="one-time-code" className="code-in" autoFocus required /></label>
      <button className="btn" disabled={busy || code.length < 6}>{busy ? "Checking…" : "Confirm number"}</button>
      <button type="button" className="linkish" onClick={() => setSent(false)}>‹ Change number</button>
      {msg && <p className="form-err" role="alert">{msg}</p>}
    </form>
  ) : (
    <form onSubmit={send} className="signin-step">
      <label className="field"><span>{label}</span>
        <span className="phone-in"><b>+91</b><input value={phone} onChange={(e) => setPhone(e.target.value.replace(/\D/g, "").slice(0, 10))} inputMode="numeric" autoComplete="tel-national" placeholder="98XXXXXXXX" required /></span></label>
      <button className="btn" disabled={busy}>{busy ? "Sending…" : "Send code"}</button>
      {msg && <p className="form-err" role="alert">{msg}</p>}
    </form>
  );
}
