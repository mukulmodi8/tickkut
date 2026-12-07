import Link from "next/link";
import { notFound, redirect } from "next/navigation";
import { currentUser } from "@/lib/auth";
import { supabaseServer } from "@/lib/supabase/server";
import { setHostStatus } from "./actions";

export const metadata = { title: "Owner", robots: { index: false } };

type AdminHost = {
  id: string; slug: string; name: string; city: string; about: string; status: "pending" | "approved" | "paused" | "closed";
  created_at: string; verified_at: string | null; phone: string | null; email: string | null; account_name: string;
  events: { title: string; slug: string; code: string; status: string }[];
};

const LABEL: Record<AdminHost["status"], string> = { pending: "Waiting for check", approved: "Approved", paused: "Paused", closed: "Rejected" };

const when = (iso: string) => new Date(iso).toLocaleString("en-IN", { timeZone: "Asia/Kolkata", day: "numeric", month: "short", hour: "numeric", minute: "2-digit" });

function Act({ host, status, label, ghost }: { host: string; status: string; label: string; ghost?: boolean }) {
  return (
    <form action={setHostStatus}>
      <input type="hidden" name="host" value={host} />
      <input type="hidden" name="status" value={status} />
      <button className={`btn small${ghost ? " ghost" : ""}`}>{label}</button>
    </form>
  );
}

/** Owner page: every host with the mobile number they gave. Call them, then approve. Hidden (404) from everyone else. */
export default async function Page() {
  const me = await currentUser();
  if (!me) redirect("/signin?next=/admin");
  const { data } = await (await supabaseServer()).rpc("admin_hosts");
  if (!data) notFound(); // not the owner
  const hosts = data as AdminHost[];
  const pending = hosts.filter((h) => h.status === "pending");
  const rest = hosts.filter((h) => h.status !== "pending");

  const card = (h: AdminHost) => {
    const digits = h.phone?.replace(/\D/g, "") ?? "";
    return (
      <li key={h.id} className="panel adm-host">
        <div className="adm-top">
          <div>
            <b>{h.name}</b> <small className={`adm-st adm-${h.status}`}>{LABEL[h.status]}</small>
            <p className="muted fine">{h.city} · signed up {when(h.created_at)}{h.account_name && h.account_name !== h.name ? ` · account: ${h.account_name}` : ""}</p>
          </div>
          <div className="adm-acts">
            {h.status !== "approved" && <Act host={h.id} status="approved" label="Approve" />}
            {h.status === "approved" && <Act host={h.id} status="paused" label="Pause" ghost />}
            {h.status === "pending" && <Act host={h.id} status="closed" label="Reject" ghost />}
          </div>
        </div>
        <p className="adm-contact">
          {h.phone ? <>
            <a className="btn small ghost" href={`tel:${h.phone}`}>Call {h.phone}</a>
            <a className="btn small ghost" href={`https://wa.me/${digits}`} target="_blank" rel="noopener noreferrer">WhatsApp</a>
          </> : <span className="muted">No phone given</span>}
          {h.email && <a className="hostlink" href={`mailto:${h.email}`}>{h.email}</a>}
        </p>
        {h.about && <p className="fine">{h.about}</p>}
        <p className="fine muted">
          {h.events.length ? <>Events: {h.events.map((e, i) => <span key={e.slug}>{i ? ", " : ""}{e.status === "published" || e.status === "coming_soon" ? <Link className="hostlink" href={`/e/${e.code}`}>{e.title}</Link> : e.title} ({e.status.replace("_", " ")})</span>)}</> : "No events yet."}
          {" · "}<Link className="hostlink" href={`/h/${h.slug}`}>Host page</Link>
        </p>
      </li>
    );
  };

  return (
    <>
      <section className="pagehead">
        <div className="wrap"><span className="badge">Owner</span><h1>Hosts</h1><p>Call or WhatsApp each new host, then approve them. Their events show to guests once approved.</p></div>
      </section>
      <div className="wrap host-page">
        <h2>Waiting for check ({pending.length})</h2>
        {pending.length ? <ul className="adm-list">{pending.map(card)}</ul> : <p className="muted">No hosts waiting. </p>}
        <h2>All other hosts ({rest.length})</h2>
        {rest.length ? <ul className="adm-list">{rest.map(card)}</ul> : <p className="muted">None yet.</p>}
      </div>
    </>
  );
}
