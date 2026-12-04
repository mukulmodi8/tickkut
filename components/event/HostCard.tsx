import Link from "next/link";
import { initials } from "@/lib/format";
import { SITE } from "@/lib/site";
import type { HostSummary } from "@/lib/types";

export function Avatar({ host }: { host: HostSummary }) {
  return <span className="avatar" style={{ background: `linear-gradient(135deg, ${host.colors[0]}, ${host.colors[1]})` }} aria-hidden="true">{initials(host.name)}</span>;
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
    </div>
  );
}
