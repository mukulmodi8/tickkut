import Link from "next/link";
import { adminGet, when } from "@/lib/admin";
import { supabaseServer } from "@/lib/supabase/server";
import { setHostPhone, setHostStatus, updateHost } from "../actions";
import HostDrafts, { type HostDraft } from "./host-drafts";
import { Back, Fold, Sure } from "./ui";

type AdminHost = {
  id: string; slug: string; name: string; city: string; about: string; status: "pending" | "approved" | "paused" | "closed";
  created_at: string; verified_at: string | null; phone: string | null; contact_phone: string | null; email: string | null;
  account_name: string; instagram: string | null; sample: boolean;
  events: { title: string; slug: string; code: string; status: string }[];
};

const LABEL: Record<AdminHost["status"], string> = { pending: "Waiting for check", approved: "Approved", paused: "Paused", closed: "Rejected" };

function Act({ host, status, label, ghost }: { host: string; status: string; label: string; ghost?: boolean }) {
  return (
    <form action={setHostStatus} className="adm-inline">
      <Back tab="hosts" />
      <input type="hidden" name="host" value={host} />
      <input type="hidden" name="status" value={status} />
      {status !== "approved" && <Sure />}
      <button className={`btn small${ghost ? " ghost" : ""}`}>{label}</button>
    </form>
  );
}

/** Every host with the mobile number they gave. Call them, then approve. */
export default async function HostsTab() {
  const [hosts, { data: cities }, drafts] = await Promise.all([
    adminGet<AdminHost[]>("admin_hosts"),
    (await supabaseServer()).from("cities").select("name").order("sort"),
    adminGet<HostDraft[]>("admin_host_drafts"),
  ]);
  if (!hosts) return <p className="form-err">Could not load the hosts.</p>;
  const pending = hosts.filter((h) => h.status === "pending");
  const rest = hosts.filter((h) => h.status !== "pending");

  const card = (h: AdminHost) => {
    const digits = h.phone?.replace(/\D/g, "") ?? "";
    return (
      <li key={h.id} className="panel adm-host">
        <div className="adm-top">
          <div>
            <b>{h.name}</b> <small className={`adm-st adm-${h.status}`}>{LABEL[h.status]}</small>{h.sample && <small className="adm-st"> Sample</small>}
            <p className="muted fine">{h.city} · signed up {when(h.created_at)}{h.account_name && h.account_name !== h.name ? ` · account: ${h.account_name}` : ""}</p>
          </div>
          <div className="adm-acts">
            {h.status !== "approved" && <Act host={h.id} status="approved" label="Approve" />}
            {h.status === "approved" && <Act host={h.id} status="paused" label="Pause" ghost />}
            {h.status === "pending" && <Act host={h.id} status="closed" label="Reject" ghost />}
            {(h.status === "paused" || h.status === "closed") && <Act host={h.id} status="pending" label="Back to waiting" ghost />}
          </div>
        </div>
        <p className="adm-contact">
          {h.phone ? <>
            <a className="btn small ghost" href={`tel:${h.phone}`}>Call {h.phone}</a>
            <a className="btn small ghost" href={`https://wa.me/${digits}`} target="_blank" rel="noopener noreferrer">WhatsApp</a>
          </> : <span className="muted">No phone given</span>}
          {h.email && <a className="hostlink" href={`mailto:${h.email}`}>{h.email}</a>}
          {h.instagram && <a className="hostlink" href={`https://instagram.com/${h.instagram}`} target="_blank" rel="noopener noreferrer">@{h.instagram}</a>}
        </p>
        {h.about && <p className="fine">{h.about}</p>}
        <p className="fine muted">
          {h.events.length ? <>Events: {h.events.map((e, i) => <span key={e.slug}>{i ? ", " : ""}{e.status === "published" || e.status === "coming_soon" ? <Link className="hostlink" href={`/e/${e.code}`}>{e.title}</Link> : e.title} ({e.status.replace("_", " ")})</span>)}</> : "No events yet."}
          {" · "}<Link className="hostlink" href={`/h/${h.slug}`}>Host page</Link>
          {" · "}<Link className="hostlink" href={`/admin?tab=events&q=${encodeURIComponent(h.name)}`}>Manage events</Link>
        </p>
        <Fold title="Edit host">
          <form action={updateHost} className="adm-form">
            <Back tab="hosts" />
            <input type="hidden" name="host" value={h.id} />
            <div className="ed-two">
              <label className="field"><span>Public name</span><input name="name" defaultValue={h.name} required minLength={2} maxLength={60} /></label>
              <label className="field"><span>City</span>
                <select name="city" defaultValue={h.city}>
                  {(cities ?? []).map((c) => <option key={c.name}>{c.name}</option>)}
                  {!(cities ?? []).some((c) => c.name === h.city) && <option>{h.city}</option>}
                </select>
              </label>
            </div>
            <label className="field"><span>About</span><textarea name="about" defaultValue={h.about} maxLength={1000} rows={3} /></label>
            <label className="field"><span>Instagram username <small>(empty = none)</small></span><input name="instagram" defaultValue={h.instagram ?? ""} maxLength={60} /></label>
            <button className="btn small">Save host</button>
          </form>
          <form action={setHostPhone} className="adm-form">
            <Back tab="hosts" />
            <input type="hidden" name="host" value={h.id} />
            <label className="field"><span>Contact phone <small>(required for hosts: it can be changed, not removed; only owners and the host see it)</small></span>
              <input name="phone" type="tel" defaultValue={h.contact_phone ?? ""} placeholder="98XXXXXXXX" required />
            </label>
            <div className="adm-row">
              <button className="btn small">Save phone</button>
            </div>
          </form>
        </Fold>
      </li>
    );
  };

  return (
    <>
      <p className="muted">Call or WhatsApp each new host, then approve them. Their events show to guests once approved. Pausing hides all their events.</p>
      <h2>Waiting for check ({pending.length})</h2>
      {pending.length ? <ul className="adm-list">{pending.map(card)}</ul> : <p className="muted">No hosts waiting.</p>}
      {drafts && <HostDrafts drafts={drafts} />}
      <h2>All other hosts ({rest.length})</h2>
      {rest.length ? <ul className="adm-list">{rest.map(card)}</ul> : <p className="muted">None yet.</p>}
    </>
  );
}
