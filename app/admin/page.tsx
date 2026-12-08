import Link from "next/link";
import { notFound, redirect } from "next/navigation";
import { currentUser } from "@/lib/auth";
import { ADMIN_TABS, doneText, errorText, isAdminTab, isOwner } from "@/lib/admin";
import BookingsTab from "./_tabs/bookings";
import CategoriesTab from "./_tabs/categories";
import EmailsTab from "./_tabs/emails";
import EventsTab from "./_tabs/events";
import HostsTab from "./_tabs/hosts";
import InboxTab from "./_tabs/inbox";
import LogTab from "./_tabs/log";
import OverviewTab from "./_tabs/overview";
import PeopleTab from "./_tabs/people";
import SettingsTab from "./_tabs/settings";

export const metadata = { title: "Owner", robots: { index: false } };

type Params = { tab?: string; q?: string; f?: string; ok?: string; err?: string };

/** Owner page: runs the whole site. Hidden (404) from everyone who is not an owner; the database checks it again
 *  in every admin_* function, and logs each change. */
export default async function Page({ searchParams }: { searchParams: Promise<Params> }) {
  const [me, sp] = await Promise.all([currentUser(), searchParams]);
  if (!me) redirect("/signin?next=/admin");
  if (!(await isOwner())) notFound();
  const tab = isAdminTab(sp.tab) ? sp.tab : "overview";
  const q = sp.q?.trim().slice(0, 100) || undefined;
  const f = sp.f?.slice(0, 20) || undefined;
  const ok = sp.ok ? doneText(sp.ok) : null;
  const title = ADMIN_TABS.find(([k]) => k === tab)?.[1] ?? "Owner";

  return (
    <>
      <section className="pagehead">
        <div className="wrap"><span className="badge">Owner</span><h1>{title}</h1></div>
      </section>
      <div className="wrap host-page adm-page">
        <nav className="adm-tabs" aria-label="Owner sections">
          {ADMIN_TABS.map(([k, label]) => (
            <Link key={k} href={`/admin?tab=${k}`} className="chip" aria-pressed={k === tab} aria-current={k === tab ? "page" : undefined}>{label}</Link>
          ))}
        </nav>
        {ok && <p className="adm-msg adm-msg-ok" role="status">{ok}</p>}
        {sp.err && <p className="adm-msg adm-msg-bad" role="alert">{errorText(sp.err)}</p>}
        {tab === "overview" && <OverviewTab />}
        {tab === "hosts" && <HostsTab />}
        {tab === "events" && <EventsTab q={q} />}
        {tab === "bookings" && <BookingsTab q={q} f={f} />}
        {tab === "people" && <PeopleTab q={q} />}
        {tab === "inbox" && <InboxTab />}
        {tab === "categories" && <CategoriesTab />}
        {tab === "settings" && <SettingsTab />}
        {tab === "emails" && <EmailsTab f={f} />}
        {tab === "log" && <LogTab />}
      </div>
    </>
  );
}
