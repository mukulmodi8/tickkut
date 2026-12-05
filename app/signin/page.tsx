import Link from "next/link";
import { redirect } from "next/navigation";
import SignInForm from "@/components/auth/SignInForm";
import Pouch from "@/components/Pouch";
import { currentUser, safeNext } from "@/lib/auth";

export const metadata = { title: "Sign in", robots: { index: false } };

type Props = { searchParams: Promise<{ as?: string; next?: string; error?: string; cat?: string }> };

const GUEST_PERKS = ["All your tickets in one place", "Entry code right on your phone", "Book in a few taps, free events too"];
const HOST_PERKS = ["List workshops and local events", "Guests book and pay online", "Ask guests your own questions"];

const HEAD = {
  host: { tag: "For hosts", h: "Sign up as a host", p: "Create your account, verify your mobile number, then tell us what you host.", side: "Fill your seats, without the WhatsApp chaos.", perks: HOST_PERKS },
  "host-login": { tag: "For hosts", h: "Host login", p: "Log in with the account you host with.", side: "Welcome back. Your guests are waiting.", perks: HOST_PERKS },
  signup: { tag: "New here", h: "Create your account", p: "Free, and takes under a minute.", side: "Workshops, meetups and local events near you.", perks: GUEST_PERKS },
  guest: { tag: "Welcome back", h: "Sign in", p: "Book tickets and see your bookings.", side: "Your next plan is one tap away.", perks: GUEST_PERKS },
};

/** Sign in or sign up (the same thing: new people get an account the first time). Hosts go on to the host form. */
export default async function Page({ searchParams }: Props) {
  const sp = await searchParams;
  const mode = sp.as === "host" || sp.as === "host-login" || sp.as === "signup" ? sp.as : "guest";
  const hostNext = `/host/apply${sp.cat ? `?cat=${encodeURIComponent(sp.cat.slice(0, 40))}` : ""}`;
  // host login from a host page (e.g. door check-in) goes back there; /host/apply sends existing hosts to the dashboard
  const back = safeNext(sp.next, "");
  const next = mode === "host-login" && back.startsWith("/host") ? back : mode.startsWith("host") ? hostNext : safeNext(sp.next, "/bookings");
  if (await currentUser()) redirect(next);
  const { tag, h, p, side, perks } = HEAD[mode];
  return (
    <section className="wrap auth">
      <div className="auth-card">
        <aside className="auth-side">
          <span className="auth-glow" aria-hidden="true" />
          <Pouch variant="white" className="auth-pouch" />
          <p className="auth-side-h">{side}</p>
          <ul className="auth-perks">
            {perks.map((x) => <li key={x}>{x}</li>)}
          </ul>
          <div className="auth-stub" aria-hidden="true">
            <span><b>ADMIT ONE</b><small>tick<em>kut</em></small></span>
            <i />
            <code>No. 0001</code>
          </div>
        </aside>
        <div className="auth-main">
          <span className="auth-tag">{tag}</span>
          <h1>{h}</h1>
          <p className="muted">{p}</p>
          <SignInForm next={next} error={sp.error} />
          {mode.startsWith("host") && <p className="muted fine">Hosts also verify a mobile number, so guests and Tickkut can reach you about your events.</p>}
          <p className="signin-alt">
            {mode === "guest" && <>New here? <Link href="/signin?as=signup">Create an account</Link><br />Want to host? <Link href="/for-hosts">Go to For hosts</Link></>}
            {mode === "signup" && <>Already have an account? <Link href="/signin">Sign in</Link></>}
            {mode.startsWith("host") && <>Just booking tickets? <Link href="/signin">Sign in as a guest</Link></>}
          </p>
        </div>
      </div>
    </section>
  );
}
