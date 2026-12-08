import Link from "next/link";
import { notFound } from "next/navigation";
import { longDate, time } from "@/lib/format";
import { guestList, hostEvent, requireHost, type Guest } from "@/lib/host";
import { SITE } from "@/lib/site";

export const metadata = { title: "Guest list", robots: { index: false } };

/** Confirmed guests of one event, grouped by date, with their answers and check-in. Download as a spreadsheet (CSV). */
export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  await requireHost(`/host/events/${id}/guests`);
  const [ev, list] = await Promise.all([hostEvent(id), guestList(id)]);
  if (!ev || !list) notFound();
  const qs = list.questions.filter((q) => q.kind !== "agree");
  const byDate = new Map<string, Guest[]>();
  for (const g of list.guests) byDate.set(g.startsAt, [...(byDate.get(g.startsAt) ?? []), g]);
  const people = list.guests.reduce((n, g) => n + g.qty, 0);
  const inside = list.guests.reduce((n, g) => n + g.checkedIn, 0);
  return (
    <>
      <section className="pagehead">
        <div className="wrap hd-head">
          <div><span className="badge">Guest list</span><h1>{ev.title}</h1><p>{people} {people === 1 ? "person" : "people"} booked · {inside} checked in</p></div>
          <div className="hd-head-links">
            {list.guests.length > 0 && <a className="btn ghost small light" href={`/host/events/${id}/guests.csv`} download>Download (CSV)</a>}
            <Link className="btn small" href={`/host/events/${id}/checkin`}>Door check-in</Link>
          </div>
        </div>
      </section>
      <div className="wrap host-page">
        {list.guests.length === 0 ? (
          <div className="empty panel"><p className="empty-big">No bookings yet.</p><p>Share your event link to get your first guests.</p></div>
        ) : [...byDate.entries()].map(([start, gs]) => (
          <section key={start} className="bk-sec">
            <h2>{longDate(start)}, {time(start)} <small className="muted">· {gs.reduce((n, g) => n + g.qty, 0)} people</small></h2>
            <div className="gl-wrap">
              <table className="gl">
                <thead><tr><th>Name</th><th>Contact</th><th>Tickets</th><th>Code</th><th>Been before?</th>{qs.map((q) => <th key={q.id}>{q.label}</th>)}<th>Checked in</th></tr></thead>
                <tbody>
                  {gs.map((g) => (
                    <tr key={g.id}>
                      <td><b>{g.name}</b></td>
                      <td>{g.phone && <a href={`tel:${g.phone}`}>{g.phone}</a>}{g.phone && g.email && <br />}{g.email && <a href={`mailto:${g.email}`}>{g.email}</a>}</td>
                      <td>{g.items}</td>
                      <td><code>{g.entryCode}</code></td>
                      <td>{g.beenBefore === null ? <span className="muted">—</span> : g.beenBefore ? "Yes" : "First time"}</td>
                      {qs.map((q) => <td key={q.id} className={q.kind === "long" ? "gl-long" : undefined}>{String(g.answers[q.id] ?? "—")}</td>)}
                      <td>{g.checkedIn ? <span className="vtick">✓ {g.checkedIn}/{g.qty}</span> : <span className="muted">0/{g.qty}</span>}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </section>
        ))}
        <p className="muted fine">Use guest details only for this event. Lists close {SITE.hostListDays} days after each date, and names and contacts are deleted after {SITE.personalDataDays} days.</p>
        <p><Link className="hostlink" href={`/host/events/${id}`}>← Back to the event</Link></p>
      </div>
    </>
  );
}
