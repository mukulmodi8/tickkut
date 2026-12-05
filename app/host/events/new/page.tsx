import EventEditor from "@/components/host/EventEditor";
import { categories, emptyEvent, requireHost } from "@/lib/host";

export const metadata = { title: "New event", robots: { index: false } };

export default async function Page() {
  const me = await requireHost("/host/events/new");
  const cats = await categories();
  return (
    <>
      <section className="pagehead"><div className="wrap"><span className="badge">Host dashboard</span><h1>New <span>event</span></h1><p>Fill in what you know. You can save a draft and finish later.</p></div></section>
      <div className="wrap host-page"><EventEditor initial={emptyEvent()} cats={cats} hostCity={me.host.city} /></div>
    </>
  );
}
