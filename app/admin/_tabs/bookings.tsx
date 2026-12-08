import Link from "next/link";
import { adminGet, money, when } from "@/lib/admin";
import { cancelBooking, markRefunded, resendEmail, setBookingPhone } from "../actions";
import { Back, Empty, Fold, Search, Sure } from "./ui";

type AdminBooking = {
  id: string; entry_code: string; created_at: string; status: string; state: string; guest_name: string | null;
  guest_phone: string | null; guest_email: string | null; ticket_paise: number; fee_paise: number; total_paise: number;
  refunded_paise: number; paid_at: string | null; razorpay_payment_id: string | null; checked_in_count: number;
  event_title: string; event_code: string; starts_at: string; session_cancelled: boolean; items: string | null;
  emails: { id: number; kind: string; sent: boolean; tries: number; status_code: number | null }[];
};

const STATE: Record<string, string> = {
  confirmed: "Confirmed", awaiting_payment: "Paying now", expired: "Checkout ran out", cancelled: "Cancelled",
  refund_due: "Refund due", refunded: "Refunded",
};

export default async function BookingsTab({ q, f }: { q?: string; f?: string }) {
  const filter = f === "refund_due" ? "refund_due" : "recent";
  const list = await adminGet<AdminBooking[]>("admin_bookings", { p_q: q ?? null, p_filter: filter });
  return (
    <>
      <Search tab="bookings" q={q} placeholder="Entry code, guest name, phone, email or event">
        <Link className={`chip`} aria-pressed={!q && filter === "recent"} href="/admin?tab=bookings">Newest</Link>
        <Link className={`chip`} aria-pressed={!q && filter === "refund_due"} href="/admin?tab=bookings&f=refund_due">Refund due</Link>
      </Search>
      <p className="muted fine">
        Refunds move money only in the Razorpay dashboard (find the payment by its id below). Then record it here with “Mark refunded”.
        Guest details are cleared automatically 90 days after the event.
      </p>
      {!list && <p className="form-err">Could not search. Type at least 2 characters.</p>}
      {list?.length === 0 && <Empty>No bookings found.</Empty>}
      <ul className="adm-list">
        {(list ?? []).map((b) => {
          const paid = Boolean(b.paid_at);
          return (
            <li key={b.id} className="panel adm-host">
              <div className="adm-top">
                <div>
                  <b>{b.entry_code}</b> <small className={`adm-st bk-state ${b.state}`}>{STATE[b.state] ?? b.state}</small>
                  <p className="fine"><Link className="hostlink" href={`/admin?tab=events&q=${b.event_code}`}>{b.event_title}</Link> · {when(b.starts_at)}{b.session_cancelled ? " (called off)" : ""}</p>
                  <p className="muted fine">
                    {b.guest_name || "No name"} · {b.guest_phone || "no phone"} · {b.guest_email || "no email"} · {b.items}
                    {b.checked_in_count > 0 ? ` · ${b.checked_in_count} checked in` : ""}
                  </p>
                  <p className="muted fine">
                    {b.total_paise ? <>Paid {money(b.total_paise)} (tickets {money(b.ticket_paise)} + fee {money(b.fee_paise)}){paid ? ` on ${when(b.paid_at)}` : " — not paid"}</> : "Free"}
                    {b.razorpay_payment_id && <> · Razorpay payment <code>{b.razorpay_payment_id}</code></>}
                    {b.refunded_paise > 0 && <> · refunded {money(b.refunded_paise)}</>}
                    {" · booked "}{when(b.created_at)}
                  </p>
                  {b.emails.length > 0 && (
                    <p className="muted fine">Emails: {b.emails.map((m) => `${m.kind} ${m.sent ? "sent" : m.status_code === 0 ? "skipped" : m.tries >= 3 ? "failed" : "waiting"}`).join(", ")}</p>
                  )}
                </div>
              </div>
              <Fold title="Change this booking">
                <div className="adm-row">
                  {(b.status === "confirmed" || b.status === "pending") && (
                    <form action={cancelBooking} className="adm-inline">
                      <Back tab="bookings" q={q} f={f} />
                      <input type="hidden" name="booking" value={b.id} />
                      <Sure label={paid ? "I'm sure (it becomes refund due)" : "I'm sure"} />
                      <button className="btn small ghost">Cancel booking</button>
                    </form>
                  )}
                  {b.status === "confirmed" && (
                    <form action={resendEmail} className="adm-inline">
                      <Back tab="bookings" q={q} f={f} />
                      <input type="hidden" name="booking" value={b.id} />
                      <input type="hidden" name="kind" value="confirmed" />
                      <button className="btn small ghost">Resend ticket email</button>
                    </form>
                  )}
                  {b.session_cancelled && (
                    <form action={resendEmail} className="adm-inline">
                      <Back tab="bookings" q={q} f={f} />
                      <input type="hidden" name="booking" value={b.id} />
                      <input type="hidden" name="kind" value="cancelled" />
                      <button className="btn small ghost">Resend “called off” email</button>
                    </form>
                  )}
                </div>
                {paid && b.status !== "refunded" && (
                  <form action={markRefunded} className="adm-row">
                    <Back tab="bookings" q={q} f={f} />
                    <input type="hidden" name="booking" value={b.id} />
                    <label className="field"><span>Refunded in Razorpay (₹)</span>
                      <input name="rupees" inputMode="decimal" defaultValue={(b.total_paise / 100).toString()} required />
                    </label>
                    <Sure />
                    <button className="btn small">Mark refunded</button>
                  </form>
                )}
                <form action={setBookingPhone} className="adm-row">
                  <Back tab="bookings" q={q} f={f} />
                  <input type="hidden" name="booking" value={b.id} />
                  <label className="field"><span>Guest phone on this booking</span>
                    <input name="phone" type="tel" defaultValue={b.guest_phone ?? ""} placeholder="98XXXXXXXX" />
                  </label>
                  <button className="btn small">Save phone</button>
                  {b.guest_phone && <><Sure label="I'm sure, remove it" required={false} /><button className="btn small ghost" name="remove" value="1" formNoValidate>Remove phone</button></>}
                </form>
              </Fold>
            </li>
          );
        })}
      </ul>
    </>
  );
}
