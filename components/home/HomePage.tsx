import Link from "next/link";
import { Suspense } from "react";
import { currentCity } from "@/lib/city";
import { currentUser } from "@/lib/auth";
import { listEvents, supabaseConfigured } from "@/lib/data";
import { supabaseServer } from "@/lib/supabase/server";
import { isLiveCity } from "@/lib/site";
import type { EventKind } from "@/lib/types";
import CityAbout from "@/components/city/CityAbout";
import { dated, isThisWeekend, slugify } from "@/lib/seo";
import HeroSlider from "./HeroSlider";
import HomeView from "./HomeView";
import HostIdeas from "./HostIdeas";
import SoonStrip from "./SoonStrip";

const HEAD = {
  workshop: { h: <>Learn something <span>new</span></>, p: "Hands-on workshops led by local makers, chefs, artists and experts." },
  event: { h: <>Go out. Meet <span>people</span>.</>, p: "House parties, meetups, board games, heritage walks and more happening near you." },
};

export interface HomePageProps {
  kind?: EventKind;
  /** set on /jabalpur pages; otherwise the visitor's chosen city */
  city?: string;
  weekend?: boolean;
  category?: string;
}

/** Home, Workshops, Local events and the city pages (/jabalpur/...) all use this page; the props narrow the list. */
export default async function HomePage({ kind, city: cityProp, weekend, category }: HomePageProps) {
  const city = cityProp ?? (await currentCity());
  const all = await listEvents(city);
  const fits = (e: (typeof all)[number]) => (!kind || e.kind === kind) && (!category || e.category === category);
  const live = dated(all).filter((e) => fits(e) && (!weekend || isThisWeekend(e.nextStart)));
  const soon = weekend ? [] : all.filter((e) => e.status === "coming_soon" && fits(e));
  // for the coming-soon strip: signed in or not, and which of these events are already on your list
  const me = soon.length && supabaseConfigured() ? await currentUser() : null;
  const soonState = !supabaseConfigured() ? "off" : me ? "in" : "out";
  const mine = me ? ((await (await supabaseServer()).from("interest").select("event_id").eq("user_id", me.id).is("opted_out_at", null)
    .in("event_id", soon.map((e) => e.id))).data ?? []).map((r) => r.event_id as string) : [];
  const head = category
    ? { h: <>{category} <span>in {city}</span></>, p: kind === "workshop" ? `Hands-on ${category.toLowerCase()} workshops in ${city}.` : `${category} happening in ${city}.` }
    : weekend ? { h: <>This <span>weekend</span></>, p: `Workshops and events in ${city} on the coming Saturday and Sunday.` }
    : kind ? HEAD[kind] : null;

  const hostBar = (
    <div className="hostbar">
      <div className="wrap hostbar-in">
        <div><b>Run a workshop or event?</b> <span>List it on Tickkut in a minute and let people in your city book spots online.</span></div>
        <Link className="btn small" href="/for-hosts">Host an event</Link>
      </div>
    </div>
  );

  if (!live.length) {
    const what = kind === "workshop" ? "workshops" : kind === "event" ? "local events" : "workshops and local events";
    return (
      <>
        {hostBar}
        <section className="empty-hero">
          <div className="wrap">
            <span className="kicker">{isLiveCity(city) ? "Lining up" : "Launching soon"} · {city}</span>
            {weekend || category ? (
              <>
                <h1>{weekend ? `Nothing on this weekend in ${city} yet` : `No ${category} dates in ${city} right now`}</h1>
                <p>New events are added by local hosts all the time. See everything coming up, or host one yourself.</p>
                <div className="empty-actions"><Link className="btn" href={`/${slugify(city)}`}>Everything in {city}</Link><Link className="btn ghost" href="/for-hosts">Host an event</Link></div>
              </>
            ) : (
              <>
                <h1>{city}&apos;s first {what}, coming your way</h1>
                <p>We&apos;re lining up the first events right now. Check back soon, or host the very first one yourself.</p>
                <div className="empty-actions"><Link className="btn" href="/for-hosts">Host the first event</Link><Link className="btn ghost" href="/bookings">My bookings</Link></div>
              </>
            )}
          </div>
        </section>
        <SoonStrip events={soon} state={soonState} mine={mine} />
        {!kind && !weekend && <HostIdeas />}
        <CityAbout city={city} />
      </>
    );
  }

  return (
    <>
      {hostBar}
      {head ? (
        <section className="pagehead"><div className="wrap"><h1>{head.h}</h1><p>{head.p}</p></div></section>
      ) : (
        <HeroSlider events={[...live].sort((a, b) => Number(b.host.verified) - Number(a.host.verified)).slice(0, 4)} />
      )}
      <SoonStrip events={soon} state={soonState} mine={mine} />
      <Suspense>
        <HomeView events={live} city={city} kind={kind} />
      </Suspense>
      {!kind && !weekend && <HostIdeas />}
      <CityAbout city={city} />
    </>
  );
}
