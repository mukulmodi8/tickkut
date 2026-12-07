import Link from "next/link";
import { redirect } from "next/navigation";
import AddPhone from "@/components/auth/AddPhone";
import { currentUser } from "@/lib/auth";
import { supabaseConfigured } from "@/lib/data";
import { SITE } from "@/lib/site";
import HostForm from "./HostForm";

export const metadata = { title: "Become a host", robots: { index: false } };

type Props = { searchParams: Promise<{ cat?: string }> };

/** After signing up as a host: verify a mobile number (only when SITE.smsOn), then the host profile. Then the host dashboard (/host).
 *  With SMS off the profile form asks for a mobile number instead, which the owner checks by hand. */
export default async function Page({ searchParams }: Props) {
  const cat = (await searchParams).cat?.slice(0, 40);
  if (!supabaseConfigured()) redirect("/for-hosts");
  const me = await currentUser();
  if (!me) redirect(`/signin?as=host${cat ? `&cat=${encodeURIComponent(cat)}` : ""}`);
  if (me.host) redirect("/host");
  if (!SITE.smsOn) {
    return (
      <>
        <section className="pagehead"><div className="wrap"><span className="badge">For hosts</span><h1>Become a <span>host</span></h1><p>One quick step. We check every host by hand.</p></div></section>
        <div className="wrap host-page account">
          <div className="panel">
            <h2>Your host profile</h2>
            <HostForm cities={SITE.liveCities} cat={cat} askPhone />
          </div>
          <p className="muted fine">We call or WhatsApp you on this number before your host profile is verified. Next you add your events from the host dashboard. Questions? <Link className="hostlink" href="/policies/contact">Contact us</Link>.</p>
        </div>
      </>
    );
  }
  return (
    <>
      <section className="pagehead"><div className="wrap"><span className="badge">For hosts</span><h1>Become a <span>host</span></h1><p>Two quick steps. We check every host by hand.</p></div></section>
      <div className="wrap host-page account">
        <div className="panel">
          <h2>1. Verify your mobile number {me.phoneVerified && <span className="vtick">✓</span>}</h2>
          {me.phoneVerified ? <p className="muted">{me.phone} is verified.</p> : <AddPhone />}
        </div>
        <div className={`panel${me.phoneVerified ? "" : " dim"}`}>
          <h2>2. Your host profile</h2>
          {me.phoneVerified ? <HostForm cities={SITE.liveCities} cat={cat} /> : <p className="muted">Verify your number first.</p>}
        </div>
        <p className="muted fine">Next you add your events from the host dashboard. Questions? <Link className="hostlink" href="/policies/contact">Contact us</Link>.</p>
      </div>
    </>
  );
}
