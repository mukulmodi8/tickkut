import Link from "next/link";
import { adminGet, when } from "@/lib/admin";
import { setEnquiry, setRatingHidden, setReport } from "../actions";
import { Back, Empty } from "./ui";

type Enquiry = { id: string; city: string; name: string; phone: string | null; email: string | null; hosts_what: string; message: string | null; handled_at: string | null; created_at: string };
type Rating = { id: string; display_name: string; stars: number; tags: string[]; review: string; host_reply: string | null; hidden: boolean; reported_at: string | null; created_at: string; event_title: string; event_code: string; host_name: string };
type Report = { id: string; reason: string; details: string; status: string; owner_note: string | null; created_at: string; event_title: string; event_code: string };

const REASON: Record<string, string> = { offplatform: "Asked to pay outside Tickkut", nohappen: "Did not happen", fake: "Fake or misleading", unsafe: "Unsafe", other: "Other" };

export default async function InboxTab() {
  const [enquiries, reports, ratings] = await Promise.all([adminGet<Enquiry[]>("admin_enquiries"), adminGet<Report[]>("admin_reports"), adminGet<Rating[]>("admin_ratings")]);
  return (
    <>
      <h2>Enquiries ({(enquiries ?? []).filter((e) => !e.handled_at).length} open)</h2>
      <p className="muted fine">People in cities that are not live yet, asking to list their events. Deleted automatically after a year.</p>
      {!enquiries?.length && <Empty>No enquiries yet.</Empty>}
      <ul className="adm-list">
        {(enquiries ?? []).map((e) => (
          <li key={e.id} className={`panel adm-host${e.handled_at ? " adm-done" : ""}`}>
            <div className="adm-top">
              <div>
                <b>{e.name}</b> <small className="adm-st">{e.city}</small>
                <p className="fine">{e.hosts_what}</p>
                {e.message && <p className="fine muted">{e.message}</p>}
                <p className="adm-contact">
                  {e.phone && <a className="btn small ghost" href={`tel:${e.phone}`}>Call {e.phone}</a>}
                  {e.email && <a className="hostlink" href={`mailto:${e.email}`}>{e.email}</a>}
                  <span className="muted fine">{when(e.created_at)}{e.handled_at ? ` · handled ${when(e.handled_at)}` : ""}</span>
                </p>
              </div>
              <form action={setEnquiry}>
                <Back tab="inbox" />
                <input type="hidden" name="id" value={e.id} />
                <input type="hidden" name="handled" value={e.handled_at ? "0" : "1"} />
                <button className={`btn small${e.handled_at ? " ghost" : ""}`}>{e.handled_at ? "Open again" : "Mark handled"}</button>
              </form>
            </div>
          </li>
        ))}
      </ul>

      <h2>Reports ({(reports ?? []).filter((r) => r.status === "open").length} open)</h2>
      <p className="muted fine">Guests' reports about events. (The site has no “report” button yet, so this stays empty until one is built.)</p>
      {!reports?.length && <Empty>No reports.</Empty>}
      <ul className="adm-list">
        {(reports ?? []).map((r) => (
          <li key={r.id} className={`panel adm-host${r.status !== "open" ? " adm-done" : ""}`}>
            <b>{REASON[r.reason] ?? r.reason}</b> <small className="adm-st">{r.status}</small>
            <p className="fine"><Link className="hostlink" href={`/admin?tab=events&q=${r.event_code}`}>{r.event_title}</Link> · {when(r.created_at)}</p>
            {r.details && <p className="fine">{r.details}</p>}
            {r.owner_note && <p className="fine muted">Your note: {r.owner_note}</p>}
            <form action={setReport} className="adm-row">
              <Back tab="inbox" />
              <input type="hidden" name="id" value={r.id} />
              <label className="field adm-grow"><span>Note (optional)</span><input name="note" maxLength={500} /></label>
              <button className="btn small" name="status" value="resolved">Resolved</button>
              <button className="btn small ghost" name="status" value="dismissed">Dismiss</button>
              {r.status !== "open" && <button className="btn small ghost" name="status" value="open">Open again</button>}
            </form>
          </li>
        ))}
      </ul>

      <h2>Guest ratings ({(ratings ?? []).filter((r) => r.reported_at).length} reported by hosts)</h2>
      <p className="muted fine">Only guests checked in at the door can rate. Hosts can reply and report, but only you can hide a rating (hidden ones stop showing and counting).</p>
      {!ratings?.length && <Empty>No ratings yet.</Empty>}
      <ul className="adm-list">
        {(ratings ?? []).map((r) => (
          <li key={r.id} className={`panel adm-host${r.hidden ? " adm-done" : ""}`}>
            <div className="adm-top">
              <div>
                <b>{"★".repeat(r.stars)}{"☆".repeat(5 - r.stars)} {r.display_name}</b>{" "}
                {r.reported_at && <small className="adm-st">reported {when(r.reported_at)}</small>}{r.hidden && <small className="adm-st">hidden</small>}
                <p className="fine"><Link className="hostlink" href={`/admin?tab=events&q=${r.event_code}`}>{r.event_title}</Link> · {r.host_name} · {when(r.created_at)}</p>
                {r.tags?.length > 0 && <p className="fine muted">{r.tags.join(" · ")}</p>}
                {r.review && <p className="fine">{r.review}</p>}
                {r.host_reply && <p className="fine muted">Host replied: {r.host_reply}</p>}
              </div>
              <form action={setRatingHidden}>
                <Back tab="inbox" />
                <input type="hidden" name="id" value={r.id} />
                <input type="hidden" name="hidden" value={r.hidden ? "0" : "1"} />
                <button className={`btn small${r.hidden ? " ghost" : ""}`}>{r.hidden ? "Show again" : "Hide"}</button>
              </form>
            </div>
          </li>
        ))}
      </ul>
    </>
  );
}
