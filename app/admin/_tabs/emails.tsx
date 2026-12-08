import Link from "next/link";
import { adminGet, when } from "@/lib/admin";
import { retryEmail } from "../actions";
import { Back, Empty } from "./ui";

type OutboxEmail = {
  id: number; booking_id: string; kind: string; to_email: string; subject: string; tries: number; status_code: number | null;
  created_at: string; sent_at: string | null; entry_code: string; state: "sent" | "skipped" | "failed" | "waiting";
};

const STATE = { sent: "Sent", skipped: "Skipped", failed: "Failed", waiting: "Waiting" };

export default async function EmailsTab({ f }: { f?: string }) {
  const filter = f === "all" ? "all" : "problems";
  const list = await adminGet<OutboxEmail[]>("admin_emails", { p_filter: filter });
  return (
    <>
      <div className="chips adm-chips">
        <Link className="chip" aria-pressed={filter === "problems"} href="/admin?tab=emails">Failed or waiting</Link>
        <Link className="chip" aria-pressed={filter === "all"} href="/admin?tab=emails&f=all">Newest 100</Link>
      </div>
      <p className="muted fine">
        Booking emails go out through Resend. A job retries every 10 minutes (3 tries over 2 days). “Skipped” means the booking was no
        longer confirmed when the email was due. Code 2xx = accepted by Resend; 4xx/5xx = Resend refused it (check the Resend dashboard).
      </p>
      {!list && <p className="form-err">Could not load the emails.</p>}
      {list?.length === 0 && <Empty>{filter === "problems" ? "No failed or waiting emails." : "No emails yet."}</Empty>}
      <ul className="adm-list">
        {(list ?? []).map((m) => (
          <li key={m.id} className="panel adm-host">
            <div className="adm-top">
              <div>
                <b>{m.subject}</b> <small className={`adm-st adm-mail-${m.state}`}>{STATE[m.state]}</small>
                <p className="muted fine">
                  {m.kind} · to {m.to_email} · booking <Link className="hostlink" href={`/admin?tab=bookings&q=${m.entry_code}`}>{m.entry_code}</Link>
                  {" · "}written {when(m.created_at)}{m.sent_at ? ` · sent ${when(m.sent_at)}` : ""} · tries {m.tries}{m.status_code != null ? ` · code ${m.status_code}` : ""}
                </p>
              </div>
              {(m.state === "failed" || m.state === "waiting") && (
                <form action={retryEmail}>
                  <Back tab="emails" f={f} />
                  <input type="hidden" name="id" value={m.id} />
                  <button className="btn small">Try again</button>
                </form>
              )}
            </div>
          </li>
        ))}
      </ul>
    </>
  );
}
