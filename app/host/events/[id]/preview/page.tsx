import Link from "next/link";
import { notFound } from "next/navigation";
import EventView from "@/components/event/EventView";
import { eventPreviewById } from "@/lib/data/supabase-source";
import { requireHost } from "@/lib/host";
import { supabaseServer } from "@/lib/supabase/server";

export const metadata = { title: "Preview event", robots: { index: false } };

/** The host's event exactly as guests will see it, before (or after) it goes live. */
export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  await requireHost(`/host/events/${id}/preview`);
  const event = await eventPreviewById(await supabaseServer(), id);
  if (!event) notFound();
  return (
    <>
      <div className="wrap preview-bar">
        <Link className="btn ghost small" href={`/host/events/${id}`}>← Back to editing</Link>
      </div>
      <EventView event={event} preview />
    </>
  );
}
