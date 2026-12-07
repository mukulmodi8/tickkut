import Link from "next/link";
import { redirect } from "next/navigation";
import AddPhone from "@/components/auth/AddPhone";
import { currentUser } from "@/lib/auth";
import { SITE } from "@/lib/site";
import { supabaseServer } from "@/lib/supabase/server";
import { stopInterest } from "./actions";

export const metadata = { title: "Your account", robots: { index: false } };

const HOST_STATUS: Record<string, string> = {
  pending: "We are checking your host profile. You can already add events (new hosts start with small limits).",
  approved: "Verified host.",
  paused: "Hosting is paused for your account. Write to us if you think this is a mistake.",
};

export default async function Page({ searchParams }: { searchParams: Promise<{ host?: string }> }) {
  const fresh = (await searchParams).host === "new";
  const me = await currentUser();
  if (!me) redirect("/signin?next=/account");
  const supabase = await supabaseServer();
  const { data: interests } = await supabase.from("interest")
    .select("id, opted_out_at, consent_similar, events(title, slug)").eq("user_id", me.id).is("opted_out_at", null);
  return (
    <>
      <section className="pagehead"><div className="wrap"><h1>Hi, <span>{me.name.split(" ")[0] || "there"}</span></h1><p>Your Tickkut account.</p></div></section>
      <div className="wrap host-page account">
        {fresh && <p className="notice cat-note"><b>Welcome to Tickkut hosting!</b> Your host profile is saved. <Link className="hostlink" href="/host">Add your first event</Link>.</p>}
        <div className="panel">
          <h2>Your details</h2>
          <dl className="kv">
            <dt>Name</dt><dd>{me.name || "—"}</dd>
            <dt>Email</dt><dd>{me.email || "—"}</dd>
            {(SITE.smsOn || me.phoneVerified) && <><dt>Mobile</dt><dd>{me.phoneVerified ? <>{me.phone} <span className="vtick">✓ verified</span></> : "Not added"}</dd></>}
          </dl>
          {SITE.smsOn && !me.phoneVerified && <AddPhone label="Add your mobile number (for SMS updates; hosts need one)" />}
        </div>

        <div className="panel">
          <h2>Hosting</h2>
          {me.host ? (
            <>
              <p>{me.host.name}: {HOST_STATUS[me.host.status] ?? me.host.status} <Link className="hostlink" href={`/h/${me.host.slug}`}>See your page</Link></p>
              <Link className="btn small" href="/host">Open host dashboard</Link>
            </>
          ) : (
            <p className="muted">Run a workshop or event? <Link className="hostlink" href="/host/apply">Become a host</Link></p>
          )}
        </div>

        {interests && interests.length > 0 && (
          <div className="panel">
            <h2>Events you are waiting for</h2>
            <ul className="plain">
              {interests.map((i) => {
                const ev = (Array.isArray(i.events) ? i.events[0] : i.events) as { title: string; slug: string } | null;
                return (
                  <li key={i.id}>
                    <span>{ev ? <Link href={`/events/${ev.slug}`}>{ev.title}</Link> : "An event"}{i.consent_similar ? " (and similar events)" : ""}</span>
                    <form action={stopInterest}><input type="hidden" name="id" value={i.id} /><button className="linkish">Stop messages</button></form>
                  </li>
                );
              })}
            </ul>
          </div>
        )}

        <form action="/auth/signout" method="post"><button className="btn ghost">Sign out</button></form>
      </div>
    </>
  );
}
