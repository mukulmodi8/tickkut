import KeepLines from "@/components/KeepLines";
import HostCard, { TrustRow } from "@/components/event/HostCard";
import InterestButton from "@/components/home/InterestButton";
import { PosterArt } from "@/components/Poster";
import ShareButton from "@/components/ShareButton";
import { currentUser } from "@/lib/auth";
import { razorpayKeys } from "@/lib/razorpay";
import { getSource } from "@/lib/data";
import { supabaseServer } from "@/lib/supabase/server";
import { duration, fromPrice, longDate, soonNote, time } from "@/lib/format";
import type { EventAccess, EventDetail } from "@/lib/types";
import BookBox from "./BookBox";

/** preview: the host's own look at an event before it is live; booking is switched off. */
export default async function EventView({ event: ev, preview = false }: { event: EventDetail; preview?: boolean }) {
  const live = (await getSource()).kind === "supabase" && !preview;
  const me = live ? await currentUser() : null;
  let already = false;
  if (me && ev.status === "coming_soon") {
    const { data } = await (await supabaseServer()).from("interest").select("id").eq("event_id", ev.id).eq("user_id", me.id).is("opted_out_at", null).limit(1);
    already = Boolean(data?.length);
  }
  let access: EventAccess | undefined;
  if (live && ev.privacy === "link_only") {
    const { data } = await (await supabaseServer()).rpc("event_access", { p_event: ev.id });
    access = data === "guest_list" || data === "code" || data === "open" ? data : undefined; // unknown: show the code box
  }
  const soon = ev.status === "coming_soon";
  const next = ev.sessions[0];
  const type = ev.kind === "workshop" ? "Workshop" : "Event";
  const free = ev.tiers.every((t) => t.pricePaise === 0);
  const sharePath = ev.privacy === "public" ? `/events/${ev.slug}` : `/e/${ev.code}`;
  const rules = [
    ev.ageLimit ? `Age: ${ev.ageLimit}.` : "",
    ev.kind === "workshop" ? "Please arrive about 10 minutes early." : "Please arrive on time. Late entry is up to the host.",
    ev.venueIsPrivate ? "The exact address is shared after you book." : "",
    "Your ticket and entry code are needed at the door.",
  ].filter(Boolean);

  return (
    <>
      <section className="ev-hero">
        <div className="bg" style={{ background: `linear-gradient(120deg, ${ev.colors[0]}, ${ev.colors[1]})` }} />
        <div className="wrap">
          <div className="ev-poster"><PosterArt {...ev} /></div>
          <div className="ev-info">
            {preview && <p className="notice" role="note"><b>Preview.</b> This is how guests will see your event. Only you can see this page, and booking is off here.</p>}
            {!preview && !ev.hostDetail.verified && <p className="notice" role="note"><b>Preview.</b> Guests cannot see this event until Tickkut approves {ev.hostDetail.name}.</p>}
            <span className="kicker">{type} · {ev.category}</span>
            <h1>{ev.title}</h1>
            <p className="tagline">{ev.tagline}</p>
            <TrustRow host={ev.hostDetail} />
            <ShareButton path={sharePath} title={ev.title} />
            <div className="tags">
              <span>{duration(ev.durationMin)}</span>{ev.language && <span>{ev.language}</span>}{ev.ageLimit && <span>Age: {ev.ageLimit}</span>}
              {ev.privacy !== "public" && <span>Private · link only</span>}
            </div>
            {soon ? (
              <>
                <div className="ev-line"><b>Date to be announced</b>{soonNote(ev.announceText) ? ` · expected ${soonNote(ev.announceText)}` : ""}</div>
                <div className="ev-line">{ev.area}, {ev.city}</div>
              </>
            ) : next ? (
              <>
                <div className="ev-line"><b>{longDate(next.startsAt)}</b> · {time(next.startsAt)}{ev.sessions.length > 1 ? ` (+${ev.sessions.length - 1} more ${ev.sessions.length > 2 ? "dates" : "date"})` : ""}</div>
                <div className="ev-line">{ev.venueIsPrivate || !ev.venueName ? ev.area : `${ev.venueName}, ${ev.area}`}, {ev.city}</div>
              </>
            ) : <div className="ev-line">Not scheduled right now</div>}
          </div>
        </div>
      </section>
      <div className="wrap ev-grid">
        <div>
          <div className="block"><h2>About this {type.toLowerCase()}</h2><KeepLines text={ev.about} /></div>
          {ev.learn.length > 0 && <div className="block"><h2>{ev.kind === "workshop" ? "What you'll learn" : "Highlights"}</h2><ul className="list">{ev.learn.map((l) => <li key={l}>{l}</li>)}</ul></div>}
          {ev.included.length > 0 && <div className="block"><h2>What&apos;s included</h2><ul className="list">{ev.included.map((l) => <li key={l}>{l}</li>)}</ul></div>}
          {!soon && (
            <div className="block">
              <h2>Before you book</h2>
              <div className="policy-box">
                <ul className="mini-list">{rules.map((r) => <li key={r}>{r}</li>)}</ul>
                <h3>Cancellation policy{free ? "" : ": Non-refundable"}</h3>
                {free ? (
                  <p>This is free. If you can&apos;t come, cancel from My bookings so someone else can have your spot.</p>
                ) : <>
                  <p>Paid tickets cannot be cancelled or refunded once booked.</p>
                  <p>If the host cancels the event, you get a full refund of everything you paid.</p>
                  <p>If the date, time or place changes, we will tell you, and you choose: keep your ticket, or cancel for a full refund.</p>
                </>}
                <p className="muted fine">By booking you accept the <a href="/policies/terms" target="_blank" rel="noopener">attendee terms</a> and this <a href="/policies/refunds" target="_blank" rel="noopener">cancellation policy</a>.</p>
              </div>
            </div>
          )}
          <div className="block"><h2>Hosted by</h2><HostCard host={ev.hostDetail} kind={ev.kind} /></div>
          <div className="block">
            <h2>Venue</h2>
            <div className="venue-card">
              <b>{ev.venueIsPrivate ? "Private venue" : ev.venueName}</b>
              <span className="muted">{ev.area}, {ev.city}</span>
              {ev.venueIsPrivate && <p className="muted fine">The exact address is shared with you after you book.</p>}
            </div>
          </div>
        </div>
        {soon ? (
          <aside className="book" id="interest">
            <h2>Coming soon</h2>
            <p className="sub">The host has not fixed the date yet{soonNote(ev.announceText) ? ` (expected ${soonNote(ev.announceText)})` : ""}. {fromPrice(ev.fromPaise).replace("From", "Tickets from")}.</p>
            <div className="int-count">Be one of the first to know when the date is out.</div>
            <InterestButton eventId={ev.id} path={sharePath} state={!live ? "off" : me ? "in" : "out"} already={already} />
          </aside>
        ) : (
          <BookBox event={ev} live={live} paidOpen={razorpayKeys() !== null} signedIn={Boolean(me)} path={sharePath} access={access}
            phone={me ? { verified: me.phone, saved: me.contactPhone } : undefined} />
        )}
      </div>
    </>
  );
}
