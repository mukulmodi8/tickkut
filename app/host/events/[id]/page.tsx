import Link from "next/link";
import { notFound } from "next/navigation";
import EventEditor from "@/components/host/EventEditor";
import GuestListBox from "@/components/host/GuestListBox";
import { categories, guestInvites, hostEvent, requireHost, STATUS_LABEL } from "@/lib/host";

export const metadata = { title: "Edit event", robots: { index: false } };

type Props = { params: Promise<{ id: string }>; searchParams: Promise<{ saved?: string }> };

export default async function Page({ params, searchParams }: Props) {
  const { id } = await params;
  const me = await requireHost(`/host/events/${id}`);
  const [ev, cats, sp, invites] = await Promise.all([hostEvent(id), categories(), searchParams, guestInvites(id)]);
  if (!ev) notFound();
  const closed = ev.status === "ended" || ev.status === "cancelled";
  const booked = ev.sessions.some((s) => s.booked);
  return (
    <>
      <section className="pagehead">
        <div className="wrap hd-head">
          <div><span className="badge">{STATUS_LABEL[ev.status]}</span><h1>{ev.title}</h1><p>Edit the details, dates and tickets.</p></div>
          {booked && <div className="hd-head-links">
            <Link className="btn ghost small light" href={`/host/events/${id}/guests`}>Guest list</Link>
            <Link className="btn small" href={`/host/events/${id}/checkin`}>Door check-in</Link>
          </div>}
        </div>
      </section>
      <div className="wrap host-page">
        {closed ? <p className="notice">This event has {ev.status === "ended" ? "ended" : "been cancelled"}, so it can no longer be changed.</p>
          : <>
            <EventEditor initial={ev} cats={cats} hostCity={me.host.city} saved={sp.saved === "1"} />
            {ev.privacy === "link_only" && <GuestListBox event={id} on={invites.on} entries={invites.entries} />}
          </>}
      </div>
    </>
  );
}
