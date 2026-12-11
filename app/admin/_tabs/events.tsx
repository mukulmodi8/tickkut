import Link from "next/link";
import { adminGet, when } from "@/lib/admin";
import { cancelDate, setEventStatus, updateEvent, changeEventType } from "../actions";
import { Back, Empty, Fold, Search, Sure } from "./ui";

type AdminEvent = {
  id: string; code: string; slug: string; title: string; tagline: string; about: string; kind: "workshop" | "event";
  category: string; city: string; area: string; venue_name: string; status: string; privacy: string; created_at: string;
  live: boolean; host_name: string; host_status: string; active_bookings: number;
  sessions: { id: string; starts_at: string; capacity: number; cancelled: boolean; sold: number; paid: number }[];
};

type Category = { name: string; kind: string; hidden: boolean };

export default async function EventsTab({ q }: { q?: string }) {
  const [events, cats] = await Promise.all([
    adminGet<AdminEvent[]>("admin_events", { p_q: q ?? null }),
    adminGet<Category[]>("admin_categories"),
  ]);
  if (!events) return <p className="form-err">Could not load the events.</p>;
  const now = Date.now();
  return (
    <>
      <Search tab="events" q={q} placeholder="Event title, host name or event code" />
      <p className="muted fine">
        Hide = back to draft (only when nobody holds a ticket). Cancel = every upcoming date is called off; guests with a ticket get
        the “called off” email, and paid tickets become “refund due” (refund them in Razorpay, then mark them refunded on Bookings).
      </p>
      {events.length === 0 && <Empty>No events{q ? " match that search" : " yet"}.</Empty>}
      <ul className="adm-list">
        {events.map((e) => {
          const open = e.status !== "cancelled" && e.status !== "ended";
          const upcoming = e.sessions.filter((s) => !s.cancelled && new Date(s.starts_at).getTime() > now);
          return (
            <li key={e.id} className="panel adm-host">
              <div className="adm-top">
                <div>
                  <b>{e.title}</b> <small className="adm-st">{e.status.replace("_", " ")}</small>
                  {e.live && <small className="adm-st adm-approved"> Live</small>}
                  {e.privacy !== "public" && <small className="adm-st"> {e.privacy.replace("_", " ")}</small>}
                  <p className="muted fine">
                    {e.host_name} ({e.host_status}) · {e.category} · {e.area}, {e.city} · code {e.code} · made {when(e.created_at)}
                  </p>
                </div>
                <div className="adm-acts">
                  {(e.live || e.status === "published" || e.status === "coming_soon") && <Link className="btn small ghost" href={`/e/${e.code}`}>Open page</Link>}
                </div>
              </div>
              {e.sessions.length > 0 && (
                <ul className="adm-dates">
                  {e.sessions.map((s) => (
                    <li key={s.id}>
                      <span className={s.cancelled ? "adm-off" : undefined}>{when(s.starts_at)}</span>
                      <span className="muted"> · {s.sold}/{s.capacity} sold{s.paid ? ` · ${s.paid} paid booking${s.paid > 1 ? "s" : ""}` : ""}{s.cancelled ? " · called off" : ""}</span>
                      {!s.cancelled && new Date(s.starts_at).getTime() > now && (
                        <form action={cancelDate} className="adm-inline">
                          <Back tab="events" q={q} />
                          <input type="hidden" name="session" value={s.id} />
                          <Sure />
                          <button className="btn small ghost">Call off this date</button>
                        </form>
                      )}
                    </li>
                  ))}
                </ul>
              )}
              {open && (
                <Fold title="Edit, hide or cancel">
                  <form action={updateEvent} className="adm-form">
                    <Back tab="events" q={q} />
                    <input type="hidden" name="event" value={e.id} />
                    <label className="field"><span>Title</span><input name="title" defaultValue={e.title} required minLength={3} maxLength={90} /></label>
                    <label className="field"><span>Tagline</span><input name="tagline" defaultValue={e.tagline} maxLength={140} /></label>
                    <label className="field"><span>About</span><textarea name="about" defaultValue={e.about} maxLength={4000} rows={4} /></label>
                    <div className="ed-two">
                      <label className="field"><span>Category</span>
                        <select name="category" defaultValue={e.category}>
                          {(cats ?? []).filter((c) => c.kind === e.kind).map((c) => <option key={c.name} value={c.name}>{c.name}{c.hidden ? " (hidden)" : ""}</option>)}
                        </select>
                      </label>
                      <label className="field"><span>Area</span><input name="area" defaultValue={e.area} required minLength={2} maxLength={60} /></label>
                    </div>
                    <label className="field"><span>Venue name</span><input name="venue_name" defaultValue={e.venue_name} maxLength={80} /></label>
                    <button className="btn small">Save event</button>
                  </form>
                  <form action={changeEventType} className="adm-form">
                    <Back tab="events" q={q} />
                    <input type="hidden" name="event" value={e.id} />
                    <label className="field"><span>Workshop or local event <small>(hosts cannot change this once the event is live)</small></span>
                      <select name="category" defaultValue={e.category}>
                        {(["workshop", "event"] as const).map((k) => (
                          <optgroup key={k} label={k === "workshop" ? "Workshop" : "Local event"}>
                            {(cats ?? []).filter((c) => c.kind === k).map((c) => <option key={c.name} value={c.name}>{c.name}{c.hidden ? " (hidden)" : ""}</option>)}
                          </optgroup>
                        ))}
                      </select>
                    </label>
                    <div className="adm-row"><Sure /><button className="btn small ghost">Change type</button></div>
                  </form>
                  <div className="adm-row">
                    {e.status !== "draft" && (
                      <form action={setEventStatus} className="adm-inline">
                        <Back tab="events" q={q} />
                        <input type="hidden" name="event" value={e.id} />
                        <input type="hidden" name="status" value="draft" />
                        <Sure />
                        <button className="btn small ghost" disabled={e.active_bookings > 0} title={e.active_bookings > 0 ? "Guests hold tickets: cancel instead" : undefined}>Hide (back to draft)</button>
                      </form>
                    )}
                    <form action={setEventStatus} className="adm-inline">
                      <Back tab="events" q={q} />
                      <input type="hidden" name="event" value={e.id} />
                      <input type="hidden" name="status" value="cancelled" />
                      <Sure label={`I'm sure (${upcoming.length} upcoming date${upcoming.length === 1 ? "" : "s"} will be called off)`} />
                      <button className="btn small adm-btn-bad">Cancel whole event</button>
                    </form>
                  </div>
                </Fold>
              )}
            </li>
          );
        })}
      </ul>
    </>
  );
}
