import Link from "next/link";
import { redirect } from "next/navigation";
import { currentUser } from "@/lib/auth";
import { SITE } from "@/lib/site";

export const metadata = { title: "Host workshops & events in Jabalpur", description: "List your workshop, class or event on Tickkut, sell tickets online and check guests in at the door.", alternates: { canonical: "/for-hosts" } };

type Props = { searchParams: Promise<{ cat?: string }> };

/** For hosts: log in or sign up as a host, and what hosting gives you. Signed-in hosts skip it and go straight to a new event;
 *  signed-in guests see only "Become a host" (no host login). */
export default async function Page({ searchParams }: Props) {
  const cat = (await searchParams).cat?.slice(0, 40);
  const next = cat ? `&cat=${encodeURIComponent(cat)}` : "";
  const me = await currentUser();
  if (me?.host) redirect("/host/events/new");
  return (
    <>
      <section className="pagehead">
        <div className="wrap">
          <span className="badge">For hosts</span>
          <h1>Host on <span>Tickkut</span></h1>
          <p>Teach a skill, run a meetup or throw a local event, and sell tickets to people in your city.</p>
        </div>
      </section>
      <div className="wrap host-page">
        {cat && <p className="notice cat-note">Great choice: <b>{cat}</b>. Sign up below and your first event starts in that category.</p>}
        <div className="host-doors">
          <div className="panel">
            <h2>New to hosting?</h2>
            <p className="muted">Sign up in two minutes with Google, your mobile number or email. We check every host by hand, then you can publish events whenever you like, from any phone.</p>
            <Link className="btn" href={me ? `/host/apply${next.replace("&", "?")}` : `/signin?as=host${next}`}>{me ? "Become a host" : "Sign up as a host"}</Link>
          </div>
          {!me && <div className="panel">
            <h2>Already a host?</h2>
            <p className="muted">Log in to publish events, see your bookings and open door check-in.</p>
            <Link className="btn ghost" href={`/signin?as=host-login${next}`}>Host login</Link>
          </div>}
        </div>
        <div className="panel host-perks">
          <h2>What you get</h2>
          <ul>
            <li>Guests pay online when they book. Your share goes to your bank account about {SITE.payoutDaysAfterEvent} days after the event.</li>
            <li>A live guest list and door check-in on any phone, with no app to install.</li>
            <li>Your own poster and event page, easy to share on WhatsApp and Instagram.</li>
            <li>Public, link-only or approval-needed events, and optional questions for your guests.</li>
          </ul>
          <h2>What it costs</h2>
          <ul>
            <li>Listing is free. No sign-up or monthly charges.</li>
            <li>You keep 100% of your ticket price, with no commission. The rules are in the <Link href="/policies/host-terms">host agreement</Link>.</li>
            <li>We check every new host by hand. Your events show to guests once we have called or messaged you and verified your profile.</li>
          </ul>
          <p className="muted fine">You use the same Tickkut account to book tickets and to host. Hosts also give us a mobile number, so we can check who they are.</p>
          <p className="muted fine">Under 18? A parent or guardian can host for you, using their own account.</p>
        </div>
      </div>
    </>
  );
}
