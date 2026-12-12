import Link from "next/link";
import { SITE } from "@/lib/site";
import AccountMenu from "./AccountMenu";
import CityPicker from "./CityPicker";
import Logo from "./Logo";
import SearchBox from "./SearchBox";
import SubNav from "./SubNav";
import ThemeToggle from "./ThemeToggle";

export type HeaderMe = { name: string; isHost: boolean } | null;

/** Where hosts start: new people go to "For hosts", existing hosts straight to their dashboard. */
/** Hosts go straight to the new-event form; everyone else to /for-hosts (which sends hosts on to the form too). */
export function hostLink(me: HeaderMe) {
  return me?.isHost ? { href: "/host/events/new", label: "Host an event" } : { href: "/for-hosts", label: "Host an event" };
}

/** Maroon top bar: logo (with SITE.logoLine under the wordmark), search, a quiet host link (desktop), city and Sign in / account menu; section links underneath.
 *  The host link is plain text on purpose: it is for hosts, so guests should not read it as a booking step. */
export default function Header({ city, me }: { city: string; me: HeaderMe }) {
  const host = hostLink(me);
  return (
    <header className="topbar">
      <div className="wrap topbar-in">
        <div className="brand">
          <Logo />
          <span className="logo-line">{SITE.logoLine}</span>
        </div>
        <SearchBox />
        <div className="top-actions">
          <Link className="host-link" href={host.href}>{host.label}</Link>
          <CityPicker city={city} />
          <ThemeToggle />
          {me ? <AccountMenu name={me.name} host={me.isHost ? { href: "/host", label: "Host dashboard" } : host} /> : <Link className="signin" href="/signin">Sign in</Link>}
        </div>
      </div>
      <SubNav />
    </header>
  );
}
