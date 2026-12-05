"use client";
import Link from "next/link";
import { usePathname } from "next/navigation";

const LINKS = [
  ["/", "Explore"],
  ["/workshops", "Workshops"],
  ["/local-events", "Local events"],
  ["/bookings", "My bookings"],
] as const;
// "For hosts" is not a guest tab (it read as a step guests must take): hosts find it on the home banner and in the footer.

/** Section links. "Live" shows when the site reads the real database (spots and new events update from it). */
export default function SubNav({ live }: { live: boolean }) {
  const path = usePathname();
  return (
    <nav className="subnav" aria-label="Sections">
      <div className="wrap subnav-in">
        {LINKS.map(([href, label]) => (
          <Link key={href} href={href} aria-current={path === href ? "page" : undefined}>{label}</Link>
        ))}
        {live && <span className="live" title="Spots and new events come straight from Tickkut"><i />Live</span>}
      </div>
    </nav>
  );
}
