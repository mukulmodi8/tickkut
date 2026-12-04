import Link from "next/link";
import CityPicker from "./CityPicker";
import Logo from "./Logo";
import SearchBox from "./SearchBox";
import SubNav from "./SubNav";

/** Maroon top bar: logo, search, city and Sign in; the section links sit underneath. */
export default function Header({ city, live, me }: { city: string; live: boolean; me: { name: string } | null }) {
  return (
    <header className="topbar">
      <div className="wrap topbar-in">
        <Logo />
        <SearchBox />
        <div className="top-actions">
          <CityPicker city={city} />
          {me ? (
            <Link className="signin me" href="/account" title="Your account">
              <span className="me-av" aria-hidden="true">{(me.name.trim()[0] || "?").toUpperCase()}</span>
              <span className="me-txt"><small>Welcome,</small>{me.name.split(/[\s@]/)[0]}</span>
            </Link>
          ) : (
            <Link className="signin" href="/signin">Sign in</Link>
          )}
        </div>
      </div>
      <SubNav live={live} />
    </header>
  );
}
