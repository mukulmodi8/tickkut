import { when } from "@/lib/admin";
import { noteHostDraft, removeHostDraft } from "../actions";
import { Back, Sure } from "./ui";

export type HostDraft = {
  profile_id: string; name: string; phone: string; city: string; instagram: string; about: string;
  started_at: string; updated_at: string; called_at: string | null; call_note: string;
  account_name: string; email: string | null; account_phone: string | null;
};

/** Typed in the last 15 minutes: maybe still filling the form, so don't call yet. */
const filling = (d: HostDraft) => Date.now() - new Date(d.updated_at).getTime() < 15 * 60e3;

/** People who started the "Become a host" form and left before finishing. Call them, ask why, note the reason. */
export default function HostDrafts({ drafts }: { drafts: HostDraft[] }) {
  const toCall = drafts.filter((d) => !d.called_at && !filling(d)).length;
  return (
    <>
      <h2>Left the host form before finishing ({toCall} to call)</h2>
      <p className="muted fine">What they typed is saved as they go. Call them, ask why they stopped, and note the reason. The list clears itself when they finish, or after 90 days.</p>
      {drafts.length === 0 ? <p className="muted">Nobody right now.</p> : (
        <ul className="adm-list">
          {drafts.map((d) => {
            const phone = d.phone ? `+91${d.phone}` : d.account_phone;
            return (
              <li key={d.profile_id} className="panel adm-host">
                <div className="adm-top">
                  <div>
                    <b>{d.name || d.account_name || "No name typed"}</b>{" "}
                    <small className={`adm-st ${d.called_at ? "adm-approved" : filling(d) ? "" : "adm-pending"}`}>
                      {d.called_at ? `Called ${when(d.called_at)}` : filling(d) ? "Still filling, maybe" : "To call"}
                    </small>
                    <p className="muted fine">{d.city || "No city"} · started {when(d.started_at)} · last typed {when(d.updated_at)}
                      {d.account_name && d.account_name !== d.name ? ` · account: ${d.account_name}` : ""}</p>
                  </div>
                </div>
                <p className="adm-contact">
                  {phone ? <>
                    <a className="btn small ghost" href={`tel:${phone}`}>Call {phone}</a>
                    <a className="btn small ghost" href={`https://wa.me/${phone.replace(/\D/g, "")}`} target="_blank" rel="noopener noreferrer">WhatsApp</a>
                  </> : <span className="muted">No phone typed yet</span>}
                  {d.email && <a className="hostlink" href={`mailto:${d.email}`}>{d.email}</a>}
                  {d.instagram && <span className="muted">Instagram: {d.instagram}</span>}
                </p>
                {d.about && <p className="fine">{d.about}</p>}
                <form action={noteHostDraft} className="adm-form">
                  <Back tab="hosts" />
                  <input type="hidden" name="profile" value={d.profile_id} />
                  <label className="field"><span>Why they stopped <small>(after the call)</small></span>
                    <textarea name="note" defaultValue={d.call_note} maxLength={500} rows={2} placeholder="e.g. Not sure about the fee; will finish tomorrow" /></label>
                  <div className="adm-row"><button className="btn small">{d.called_at ? "Update note" : "Save note, mark called"}</button></div>
                </form>
                <form action={removeHostDraft} className="adm-inline">
                  <Back tab="hosts" />
                  <input type="hidden" name="profile" value={d.profile_id} />
                  <Sure />
                  <button className="btn small ghost">Remove from list</button>
                </form>
              </li>
            );
          })}
        </ul>
      )}
    </>
  );
}
