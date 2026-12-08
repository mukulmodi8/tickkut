import Link from "next/link";
import { adminGet, when } from "@/lib/admin";
import { setOwner, setUserPhone } from "../actions";
import { Back, Empty, Fold, Search, Sure } from "./ui";

type Person = {
  id: string; full_name: string; email: string | null; phone: string | null; contact_phone: string | null; is_owner: boolean;
  created_at: string; me: boolean; booking_count: number;
  host: { slug: string; name: string; status: string } | null;
  bookings: { entry_code: string; status: string; paid: boolean; title: string; starts_at: string }[];
};

export default async function PeopleTab({ q }: { q?: string }) {
  const people = await adminGet<Person[]>("admin_users", { p_q: q ?? null });
  return (
    <>
      <Search tab="people" q={q} placeholder="Name, email or phone" />
      <p className="muted fine">
        Newest 50 accounts, or those matching the search. Sign-in emails and sign-in phones cannot be changed here; the “booking number”
        is the number a person typed on the booking form.
      </p>
      {!people && <p className="form-err">Could not search. Type at least 2 characters.</p>}
      {people?.length === 0 && <Empty>Nobody found.</Empty>}
      <ul className="adm-list">
        {(people ?? []).map((p) => (
          <li key={p.id} className="panel adm-host">
            <div className="adm-top">
              <div>
                <b>{p.full_name || "No name"}</b>
                {p.is_owner && <small className="adm-st adm-approved"> Owner</small>}
                {p.me && <small className="adm-st"> You</small>}
                {p.host && <small className="adm-st"> Host: <Link className="hostlink" href={`/h/${p.host.slug}`}>{p.host.name}</Link> ({p.host.status})</small>}
                <p className="muted fine">
                  {p.email ?? "no email"} · sign-in phone {p.phone ?? "none"} · booking number {p.contact_phone ?? "none"} · joined {when(p.created_at)} · {p.booking_count} bookings
                </p>
              </div>
            </div>
            {p.bookings.length > 0 && (
              <ul className="adm-dates">
                {p.bookings.map((b) => (
                  <li key={b.entry_code}>
                    <Link className="hostlink" href={`/admin?tab=bookings&q=${b.entry_code}`}>{b.entry_code}</Link>
                    <span className="muted"> · {b.title} · {when(b.starts_at)} · {b.status}{b.paid ? " (paid)" : ""}</span>
                  </li>
                ))}
              </ul>
            )}
            <Fold title="Change">
              <form action={setUserPhone} className="adm-row">
                <Back tab="people" q={q} />
                <input type="hidden" name="user" value={p.id} />
                <label className="field"><span>Booking number</span>
                  <input name="phone" type="tel" defaultValue={p.contact_phone ?? ""} placeholder="98XXXXXXXX" />
                </label>
                <button className="btn small">Save number</button>
                {p.contact_phone && <><Sure label="I'm sure, remove it" required={false} /><button className="btn small ghost" name="remove" value="1" formNoValidate>Remove number</button></>}
              </form>
              <form action={setOwner} className="adm-row">
                <Back tab="people" q={q} />
                <input type="hidden" name="user" value={p.id} />
                <input type="hidden" name="on" value={p.is_owner ? "0" : "1"} />
                <Sure label={p.is_owner ? (p.me ? "I'm sure: I lose owner access" : "I'm sure") : "I'm sure: they can do everything on this page"} />
                <button className="btn small ghost">{p.is_owner ? "Remove as owner" : "Make owner"}</button>
              </form>
            </Fold>
          </li>
        ))}
      </ul>
    </>
  );
}
