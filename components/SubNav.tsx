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

/** Section links. (The "Live" dot sits under the logo in Header, so it is not pushed off-screen on phones.) */
export default function SubNav() {
  const path = usePathname();
  return (
    <nav className="subnav" aria-label="Sections">
      <div className="wrap subnav-in">
        {LINKS.map(([href, label]) => (
          <Link key={href} href={href} aria-current={path === href ? "page" : undefined}>{label}</Link>
        ))}
      </div>
    </nav>
  );
}
