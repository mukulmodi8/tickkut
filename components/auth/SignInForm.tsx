"use client";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { useState } from "react";
import { SITE } from "@/lib/site";
import { supabaseBrowser, supabaseReady } from "@/lib/supabase/browser";

type Step = "pick" | "phone" | "email" | "code" | "name";

const GOOGLE = (
  <svg width="18" height="18" viewBox="0 0 48 48" aria-hidden="true"><path fill="#FFC107" d="M43.6 20.5H42V20H24v8h11.3C33.7 32.7 29.2 36 24 36c-6.6 0-12-5.4-12-12s5.4-12 12-12c3.1 0 5.8 1.2 7.9 3.1l5.7-5.7C34 6.1 29.3 4 24 4 12.9 4 4 12.9 4 24s8.9 20 20 20 20-8.9 20-20c0-1.3-.1-2.4-.4-3.5z" /><path fill="#FF3D00" d="M6.3 14.7l6.6 4.8C14.7 15.1 19 12 24 12c3.1 0 5.8 1.2 7.9 3.1l5.7-5.7C34 6.1 29.3 4 24 4 16.3 4 9.7 8.3 6.3 14.7z" /><path fill="#4CAF50" d="M24 44c5.2 0 9.9-2 13.4-5.2l-6.2-5.2C29.2 35.1 26.7 36 24 36c-5.2 0-9.6-3.3-11.3-7.9l-6.5 5C9.5 39.6 16.2 44 24 44z" /><path fill="#1976D2" d="M43.6 20.5H42V20H24v8h11.3c-.8 2.2-2.2 4.2-4.1 5.6l6.2 5.2C37 39.2 44 34 44 24c0-1.3-.1-2.4-.4-3.5z" /></svg>
);

const PHONE = (
  <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" aria-hidden="true"><rect x="6" y="2.5" width="12" height="19" rx="2.5" /><path d="M10.5 18.5h3" /></svg>
);
const MAIL = (
  <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinejoin="round" aria-hidden="true"><rect x="3" y="5" width="18" height="14" rx="2.5" /><path d="m4 7 8 6 8-6" /></svg>
);

/** Continue with Google, mobile number + SMS code (only when SITE.smsOn), or email code. New people are signed up the same way. */
export default function SignInForm({ next, error }: { next: string; error?: string }) {
  const router = useRouter();
  const [step, setStep] = useState<Step>("pick");
  const [phone, setPhone] = useState("");
  const [email, setEmail] = useState("");
  const [code, setCode] = useState("");
  const [name, setName] = useState("");
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState(error === "google" ? "Google sign-in did not finish. Please try again." : "");
  const via = step === "code" ? (phone ? "phone" : "email") : null;

  if (!supabaseReady) {
    return (
      <div className="signin-box">
        <button className="btn google block" disabled>{GOOGLE} Continue with Google</button>
        <div className="auth-two">
          <button className="btn ghost auth-opt" disabled>{PHONE}<span>Mobile<small>SMS code</small></span></button>
          <button className="btn ghost auth-opt" disabled>{MAIL}<span>Email<small>Email code</small></span></button>
        </div>
        <p className="notice">Sign-in switches on as soon as the Tickkut database is connected. Nothing is needed from you yet.</p>
      </div>
    );
  }

  const supabase = supabaseBrowser();
  const fail = (m: string) => { setMsg(m); setBusy(false); };

  async function google() {
    setBusy(true);
    const { error } = await supabase.auth.signInWithOAuth({
      provider: "google",
      options: { redirectTo: `${location.origin}/auth/callback?next=${encodeURIComponent(next)}` },
    });
    if (error) fail("Could not open Google sign-in. Please try again.");
  }

  async function sendCode(e: React.FormEvent) {
    e.preventDefault();
    setMsg(""); setBusy(true);
    if (step === "phone") {
      if (!/^[6-9]\d{9}$/.test(phone)) return fail("Enter your 10-digit mobile number.");
      const { error } = await supabase.auth.signInWithOtp({ phone: `+91${phone}` });
      if (error) return fail(error.status === 429 ? "Too many tries. Please wait a minute and try again." : "Could not send the code. Check the number and try again.");
    } else {
      if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return fail("Enter a valid email address.");
      const { error } = await supabase.auth.signInWithOtp({ email, options: { shouldCreateUser: true } });
      if (error) return fail(error.status === 429 ? "Too many tries. Please wait a minute and try again." : "Could not send the code. Please try again.");
    }
    setBusy(false); setCode(""); setStep("code");
  }

  async function verify(e: React.FormEvent) {
    e.preventDefault();
    setMsg(""); setBusy(true);
    const token = code.replace(/\D/g, "");
    const { data, error } = via === "phone"
      ? await supabase.auth.verifyOtp({ phone: `+91${phone}`, token, type: "sms" })
      : await supabase.auth.verifyOtp({ email, token, type: "email" });
    if (error || !data.user) return fail("That code is not right, or it has expired. Try again or ask for a new code.");
    const { data: p } = await supabase.from("profiles").select("full_name").eq("id", data.user.id).maybeSingle();
    if (!p?.full_name) { setBusy(false); setStep("name"); return; }
    done();
  }

  async function saveName(e: React.FormEvent) {
    e.preventDefault();
    const n = name.trim().replace(/\s+/g, " ");
    if (n.length < 2) return fail("Please enter your name.");
    setBusy(true);
    const { data: { user } } = await supabase.auth.getUser();
    if (user) await supabase.from("profiles").update({ full_name: n.slice(0, 60) }).eq("id", user.id);
    done();
  }

  function done() {
    router.replace(next);
    router.refresh();
  }

  return (
    <div className="signin-box">
      {step === "pick" && <>
        <button className="btn google block" onClick={google} disabled={busy}>{GOOGLE} {busy ? "Opening Google…" : "Continue with Google"}</button>
        <p className="auth-or"><span>{SITE.smsOn ? "or get a one-time code" : "or get a code by email"}</span></p>
        {SITE.smsOn ? (
          <div className="auth-two">
            <button className="btn ghost auth-opt" onClick={() => { setMsg(""); setEmail(""); setStep("phone"); }}>{PHONE}<span>Mobile<small>SMS code</small></span></button>
            <button className="btn ghost auth-opt" onClick={() => { setMsg(""); setPhone(""); setStep("email"); }}>{MAIL}<span>Email<small>Email code</small></span></button>
          </div>
        ) : (
          <button className="btn ghost block" onClick={() => { setMsg(""); setPhone(""); setStep("email"); }}>{MAIL} Continue with email</button>
        )}
      </>}

      {(step === "phone" || step === "email") && (
        <form onSubmit={sendCode} className="signin-step">
          {step === "phone" ? (
            <label className="field">
              <span>Mobile number</span>
              <span className="phone-in"><b>+91</b><input value={phone} onChange={(e) => setPhone(e.target.value.replace(/\D/g, "").slice(0, 10))}
                inputMode="numeric" autoComplete="tel-national" placeholder="98XXXXXXXX" autoFocus required /></span>
            </label>
          ) : (
            <label className="field">
              <span>Email</span>
              <input type="email" value={email} onChange={(e) => setEmail(e.target.value.trim())} autoComplete="email" placeholder="you@example.com" autoFocus required />
            </label>
          )}
          <button className="btn block" disabled={busy}>{busy ? "Sending…" : "Send code"}</button>
          <button type="button" className="linkish" onClick={() => setStep("pick")}>‹ Other ways to sign in</button>
        </form>
      )}

      {step === "code" && (
        <form onSubmit={verify} className="signin-step">
          <p className="muted">We sent a 6-digit code to <b>{via === "phone" ? `+91 ${phone}` : email}</b>.</p>
          <label className="field">
            <span>Code</span>
            <input value={code} onChange={(e) => setCode(e.target.value.replace(/\D/g, "").slice(0, 6))} inputMode="numeric"
              autoComplete="one-time-code" placeholder="123456" className="code-in" autoFocus required />
          </label>
          <button className="btn block" disabled={busy || code.length < 6}>{busy ? "Checking…" : "Continue"}</button>
          <button type="button" className="linkish" onClick={() => setStep(via === "phone" ? "phone" : "email")}>‹ Change {via === "phone" ? "number" : "email"} or send a new code</button>
        </form>
      )}

      {step === "name" && (
        <form onSubmit={saveName} className="signin-step">
          <p className="muted">One last thing: what should hosts call you?</p>
          <label className="field">
            <span>Your name</span>
            <input value={name} onChange={(e) => setName(e.target.value)} autoComplete="name" maxLength={60} autoFocus required />
          </label>
          <button className="btn block" disabled={busy}>Save and continue</button>
        </form>
      )}

      {msg && <p className="form-err" role="alert">{msg}</p>}
      {step !== "name" && (
        <p className="muted fine">By continuing you agree to the <Link href="/policies/terms">attendee terms</Link> and the <Link href="/policies/privacy">privacy policy</Link>.</p>
      )}
    </div>
  );
}
