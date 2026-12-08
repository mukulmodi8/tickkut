import Link from "next/link";
import { POLICIES } from "@/content/policies";
import Logo from "./Logo";

// The host agreement (which states the convenience fee amount) is linked from For hosts, not here: guests see the fee only at checkout.
export default function Footer({ devSeed }: { devSeed: boolean }) {
  return (
    <footer className="footer">
      <div className="wrap foot-row">
        <Logo place="footer" />
        <span>Tickkut · Book workshops, experiences and local events near you.</span>
        <nav className="foot-links" aria-label="Policies">
          <Link href="/for-hosts"><b>Host on Tickkut</b></Link>
          {POLICIES.filter((p) => p.slug !== "host-terms").map((p) => <Link key={p.slug} href={`/policies/${p.slug}`}>{p.short}</Link>)}
          <Link href="/policies/contact#grievance">Grievance</Link>
        </nav>
        {devSeed && <span className="dev-note">Development: showing local sample events from scripts/seed (not connected to Supabase).</span>}
      </div>
    </footer>
  );
}
