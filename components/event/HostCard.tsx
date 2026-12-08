import Link from "next/link";
import { initials } from "@/lib/format";
import { instagramUrl } from "@/lib/instagram";
import { SITE } from "@/lib/site";
import type { HostSummary } from "@/lib/types";

export function Avatar({ host }: { host: HostSummary }) {
  return <span className="avatar" style={{ background: `linear-gradient(135deg, ${host.colors[0]}, ${host.colors[1]})` }} aria-hidden="true">{initials(host.name)}</span>;
}

/** Instagram icon that opens the host's Instagram profile in a new tab. */
export function InstagramLink({ handle }: { handle: string }) {
  return (
    <a className="insta" href={instagramUrl(handle)} target="_blank" rel="noopener noreferrer nofollow"
      aria-label={`@${handle} on Instagram`} title={`@${handle} on Instagram`}>
      <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" aria-hidden="true">
        <rect x="3" y="3" width="18" height="18" rx="5" /><circle cx="12" cy="12" r="4.2" /><circle cx="17.4" cy="6.6" r="1.1" fill="currentColor" stroke="none" />
      </svg>
    </a>
  );
}

/** The badges under a host's name: Verified (or New host), and the score once there are enough ratings. */
export function TrustRow({ host }: { host: HostSummary }) {
  return (
    <div className="trustrow">
      {host.verified ? <span className="vbadge" title="Tickkut has checked this host">✓ Verified host</span> : <span className="nbadge">New host</span>}
      {host.rating && host.rating.count >= SITE.ratingMinShow && (
        <span className="rate-chip"><span className="s">★</span> {host.rating.avg.toFixed(1)} <small>· {host.rating.count} ratings</small></span>
      )}
    </div>
  );
}

export default function HostCard({ host, kind }: { host: HostSummary; kind: "workshop" | "event" }) {
  return (
    <div className="hostcard">
      <Avatar host={host} />
      <div>
        <b>{host.name}</b>
        <div className="muted hostcard-sub">Local {kind} host · <Link className="hostlink" href={`/h/${host.slug}`}>See their page</Link></div>
      </div>
      {host.instagram && <InstagramLink handle={host.instagram} />}
    </div>
  );
}
