import Link from "next/link";
import { redirect } from "next/navigation";
import AddPhone from "@/components/auth/AddPhone";
import { currentUser } from "@/lib/auth";
import { SITE } from "@/lib/site";
import { supabaseServer } from "@/lib/supabase/server";
import { saveHostProfile, saveMyDetails, stopInterest } from "./actions";

export const metadata = { title: "Your account", robots: { index: false } };

const HOST_STATUS: Record<string, string> = {
  pending: "We are checking your host profile. You can already add events (new hosts start with small limits).",
  approved: "Verified host.",
  paused: "Hosting is paused for your account. Write to us if you think this is a mistake.",
};

const DONE: Record<string, string> = { details: "Your details are saved.", host: "Your host details are saved." };

const ERRORS: Record<string, string> = {
  name: "Your name should be 2 to 60 characters.",
  phone: "That is not a 10-digit mobile number. Fix it, or leave it empty to remove it.",
  save: "Could not save your details. Please try again.",
  host_phone: "Please enter your 10-digit mobile number. Hosts need one, so we can reach you about your events.",
  host_instagram: "That Instagram username does not look right. Type it like mitti.studio, or leave it empty.",
  host_about: "\"About you\" can be up to 1,000 characters.",
  host_save: "Could not save your host details. Please try again.",
};

/** The 10 digits of a +91 number, for the edit boxes. */
const tenDigits = (p: string | null) => (p ? p.replace(/^\+91/, "") : "");

export default async function Page({ searchParams }: { searchParams: Promise<{ host?: string; ok?: string; err?: string }> }) {
  const sp = await searchParams;
  const fresh = sp.host === "new";
  const me = await currentUser();
  if (!me) redirect("/signin?next=/account");
  const supabase = await supabaseServer();
  const { data: interests } = await supabase.from("interest")
    .select("id, opted_out_at, consent_similar, events(title, slug)").eq("user_id", me.id).is("opted_out_at", null);
  const { data: host } = me.host ? await supabase.from("hosts").select("id, about, instagram").eq("profile_id", me.id).maybeSingle() : { data: null };
  const { data: contact } = host ? await supabase.from("host_contacts").select("phone").eq("host_id", host.id).maybeSingle() : { data: null };
  const hostPhone = contact?.phone ?? (me.phoneVerified ? me.phone : null);
  const done = sp.ok ? DONE[sp.ok] : undefined;
  const error = sp.err ? ERRORS[sp.err] : undefined;
  const msg = (forHost: boolean) => (forHost === Boolean(sp.ok?.startsWith("host") || sp.err?.startsWith("host")) ? (
    <>{done && <p className="booked-banner" role="status">{done}</p>}{error && <p className="book-error" role="alert">{error}</p>}</>
  ) : null);
  return (
    <>
      <section className="pagehead"><div className="wrap"><h1>Hi, <span>{me.name.split(" ")[0] || "there"}</span></h1><p>Your Tickkut account.</p></div></section>
      <div className="wrap host-page account">
        {fresh && <p className="notice cat-note"><b>Welcome to Tickkut hosting!</b> Your host profile is saved. <Link className="hostlink" href="/host">Add your first event</Link>.</p>}
        <div className="panel" id="details">
          <h2>Your details</h2>
          {msg(false)}
          <dl className="kv">
            <dt>Email</dt><dd>{me.email || "—"}</dd>
            {(SITE.smsOn || me.phoneVerified) && <><dt>Mobile</dt><dd>{me.phoneVerified ? <>{me.phone} <span className="vtick">✓ verified</span></> : "Not added"}</dd></>}
          </dl>
          {SITE.smsOn && !me.phoneVerified && <AddPhone label="Add your mobile number (for SMS updates; hosts need one)" />}
          <form action={saveMyDetails} className="account-form">
            <label className="field"><span>Name</span>
              <input name="name" defaultValue={me.name} minLength={2} maxLength={60} autoComplete="name" required /></label>
            {!me.phoneVerified && (
              <label className="field"><span>Booking number <small>(filled in when you book; leave empty to remove it)</small></span>
                <span className="phone-in"><b>+91</b><input name="phone" defaultValue={tenDigits(me.contactPhone)} inputMode="numeric"
                  autoComplete="tel-national" pattern="[6-9][0-9]{9}" maxLength={10} placeholder="98XXXXXXXX" title="Your 10-digit mobile number" /></span></label>
            )}
            <button className="btn small">Save my details</button>
          </form>
        </div>

        <div className="panel">
          <h2>Hosting</h2>
          {me.host ? (
            <>
              <p>{me.host.name}: {HOST_STATUS[me.host.status] ?? me.host.status} <Link className="hostlink" href={`/h/${me.host.slug}`}>See your page</Link></p>
              <Link className="btn small" href="/host">Open host dashboard</Link>
              <h3 id="host">Your host details</h3>
              {msg(true)}
              {!hostPhone && !sp.err && (
                <p className="book-error" role="alert">Please add your mobile number. Your events can only go on sale once we can reach you.</p>
              )}
              <form action={saveHostProfile} className="account-form">
                <label className="field"><span>Mobile number <small>(required; only Tickkut sees it)</small></span>
                  <span className="phone-in"><b>+91</b><input name="phone" defaultValue={tenDigits(hostPhone)} inputMode="numeric"
                    autoComplete="tel-national" pattern="[6-9][0-9]{9}" maxLength={10} placeholder="98XXXXXXXX" title="Your 10-digit mobile number" required /></span></label>
                <label className="field"><span>Instagram <small>(optional, shown on your events)</small></span>
                  <span className="phone-in"><b>@</b><input name="instagram" defaultValue={host?.instagram ?? ""} maxLength={80} autoComplete="off"
                    autoCapitalize="none" spellCheck={false} placeholder="your.instagram" /></span></label>
                <label className="field"><span>About you <small>(optional, shown on your page)</small></span>
                  <textarea name="about" defaultValue={host?.about ?? ""} maxLength={1000} rows={4} /></label>
                <p className="muted fine">Your host name ({me.host.name}) and city ({me.host.city}) stay as they are. To change them, write to us at {SITE.contactEmail}.</p>
                <button className="btn small">Save host details</button>
              </form>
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
