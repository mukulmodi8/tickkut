import Link from "next/link";
import { notFound } from "next/navigation";
import CheckIn from "@/components/host/CheckIn";
import { longDate, time } from "@/lib/format";
import { guestList, hostEvent, requireHost } from "@/lib/host";

export const metadata = { title: "Door check-in", robots: { index: false } };

/** At the door: type a guest's entry code to let them in. Works from 12 hours before a date until 24 hours after. */
export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  await requireHost(`/host/events/${id}/checkin`);
  const [ev, list] = await Promise.all([hostEvent(id), guestList(id)]);
  if (!ev || !list) notFound();
  const now = Date.now();
  const open = (iso: string) => { const t = new Date(iso).getTime(); return now >= t - 12 * 36e5 && now <= t + 24 * 36e5; };
  const today = list.guests.filter((g) => open(g.startsAt));
  const next = ev.sessions.filter((s) => !s.cancelled && new Date(s.startsAt).getTime() > now).sort((a, b) => a.startsAt.localeCompare(b.startsAt))[0];
  return (
    <>
      <section className="pagehead"><div className="wrap"><span className="badge">Door check-in</span><h1>{ev.title}</h1>
        <p>{today.length ? `${longDate(today[0]!.startsAt)}, ${time(today[0]!.startsAt)}` : "Scan each guest's ticket QR, or type their 6-character entry code."}</p></div></section>
      <div className="wrap host-page ci-page">
        {today.length === 0 && (
          <p className="notice cat-note">Check-in opens 12 hours before a date starts.{next ? ` Your next date is ${longDate(next.startsAt)}, ${time(next.startsAt)}.` : ""}</p>
        )}
        <CheckIn eventId={id} guests={today.map((g) => ({ id: g.id, name: g.name, code: g.entryCode, qty: g.qty, checkedIn: g.checkedIn, items: g.items }))} />
        <p><Link className="hostlink" href={`/host/events/${id}/guests`}>Full guest list</Link> · <Link className="hostlink" href="/host">Dashboard</Link></p>
      </div>
    </>
  );
}
