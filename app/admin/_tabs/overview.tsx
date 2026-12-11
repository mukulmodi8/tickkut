import Link from "next/link";
import { adminGet, money, when } from "@/lib/admin";
import { removeSampleData } from "../actions";
import type { HostDraft } from "./host-drafts";
import { Back, Sure } from "./ui";

type Overview = {
  hosts: Record<"pending" | "approved" | "paused" | "closed", number>;
  events: Record<"live" | "draft" | "coming_soon" | "published" | "cancelled" | "ended", number>;
  bookings: { confirmed: number; pending: number; cancelled: number; refund_due: number; refunded: number;
    ticket_paise: number; fee_paise: number; refunded_paise: number; refund_due_paise: number };
  tickets: number;
  emails: Record<"sent" | "skipped" | "failed" | "waiting", number>;
  people: number; owners: number; enquiries_open: number; reports_open: number;
  sample: { hosts: number };
};

type LogRow = { id: number; action: string; target: string; created_at: string; actor: string };
type SampleCounts = { accounts: number; hosts: number; events: number; bookings: number };

function Stat({ label, value, href, warn }: { label: string; value: string | number; href?: string; warn?: boolean }) {
  const body = <><b className={warn ? "adm-warn" : undefined}>{value}</b><span>{label}</span></>;
  return href ? <Link href={href} className="panel adm-stat">{body}</Link> : <div className="panel adm-stat">{body}</div>;
}

export default async function OverviewTab() {
  const [o, log, sample, drafts] = await Promise.all([
    adminGet<Overview>("admin_overview"),
    adminGet<LogRow[]>("admin_log_list", { p_limit: 10 }),
    adminGet<SampleCounts>("admin_sample_counts"),
    adminGet<HostDraft[]>("admin_host_drafts"),
  ]);
  // left the host form at least 15 minutes ago and not called yet
  const toCall = (drafts ?? []).filter((d) => !d.called_at && Date.now() - new Date(d.updated_at).getTime() >= 15 * 60e3).length;
  if (!o) return <p className="form-err">Could not load the counts. Has the newest database update been deployed?</p>;
  const b = o.bookings;
  return (
    <>
      <h2>To do</h2>
      <div className="adm-stats">
        <Stat label="hosts waiting for a check" value={o.hosts.pending} href="/admin?tab=hosts" warn={o.hosts.pending > 0} />
        <Stat label="left the host form (call them)" value={toCall} href="/admin?tab=hosts" warn={toCall > 0} />
        <Stat label={`bookings to refund (${money(b.refund_due_paise)})`} value={b.refund_due} href="/admin?tab=bookings&f=refund_due" warn={b.refund_due > 0} />
        <Stat label="emails failed" value={o.emails.failed} href="/admin?tab=emails" warn={o.emails.failed > 0} />
        <Stat label="open enquiries" value={o.enquiries_open} href="/admin?tab=inbox" warn={o.enquiries_open > 0} />
        <Stat label="open reports" value={o.reports_open} href="/admin?tab=inbox" warn={o.reports_open > 0} />
      </div>

      <h2>Site</h2>
      <div className="adm-stats">
        <Stat label={`hosts approved (${o.hosts.paused} paused, ${o.hosts.closed} rejected)`} value={o.hosts.approved} href="/admin?tab=hosts" />
        <Stat label={`events live now (${o.events.draft} drafts, ${o.events.ended + o.events.cancelled} over or cancelled)`} value={o.events.live} href="/admin?tab=events" />
        <Stat label="accounts" value={o.people} href="/admin?tab=people" />
        <Stat label="owners" value={o.owners} />
      </div>

      <h2>Bookings and money</h2>
      <div className="adm-stats">
        <Stat label={`confirmed bookings (${o.tickets} tickets)`} value={b.confirmed} href="/admin?tab=bookings" />
        <Stat label="ticket money (to hosts)" value={money(b.ticket_paise)} />
        <Stat label="convenience fees (before Razorpay's cut)" value={money(b.fee_paise)} />
        <Stat label="refunded so far" value={money(b.refunded_paise)} />
        <Stat label="unpaid checkouts open" value={b.pending} />
        <Stat label="cancelled (unpaid or free)" value={b.cancelled} />
      </div>

      <h2>Booking emails</h2>
      <div className="adm-stats">
        <Stat label="sent" value={o.emails.sent} href="/admin?tab=emails&f=all" />
        <Stat label="waiting to send" value={o.emails.waiting} href="/admin?tab=emails" />
        <Stat label="failed" value={o.emails.failed} href="/admin?tab=emails" warn={o.emails.failed > 0} />
        <Stat label="skipped (booking no longer confirmed)" value={o.emails.skipped} />
      </div>

      <h2>Latest admin changes</h2>
      {log?.length ? (
        <ul className="adm-log">
          {log.map((l) => <li key={l.id}><span className="muted">{when(l.created_at)}</span> {l.actor}: <b>{l.action.replaceAll("_", " ")}</b></li>)}
        </ul>
      ) : <p className="muted">No changes yet.</p>}
      <p><Link className="hostlink" href="/admin?tab=log">Whole admin log</Link></p>

      {sample && sample.accounts > 0 && (
        <section className="panel adm-danger">
          <h2>Remove the sample data</h2>
          <p>
            The site still shows sample content: <b>{sample.hosts}</b> hosts, <b>{sample.events}</b> events and <b>{sample.bookings}</b> bookings
            ({sample.accounts} accounts ending in @sample.tickkut.invalid). Removing it deletes all of that for good. Your real hosts,
            events and bookings are not touched.
          </p>
          <form action={removeSampleData} className="adm-row">
            <Back tab="overview" />
            <label className="field adm-grow"><span>Type <b>REMOVE SAMPLE DATA</b> to confirm</span>
              <input name="words" autoComplete="off" required pattern="REMOVE SAMPLE DATA" />
            </label>
            <Sure />
            <button className="btn small adm-btn-bad">Remove sample data</button>
          </form>
        </section>
      )}
    </>
  );
}
