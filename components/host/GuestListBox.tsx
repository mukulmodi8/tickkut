"use client";
import { startTransition, useActionState, useState } from "react";
import { saveGuestList, type GuestListState } from "@/lib/actions/host";

/** Link-only events: the host lists who may book. Then a forwarded link or code is no use to anyone else. */
export default function GuestListBox({ event, on, entries }: { event: string; on: boolean; entries: string[] }) {
  const [state, action, pending] = useActionState<GuestListState, FormData>(saveGuestList.bind(null, event), {});
  const [checked, setChecked] = useState(on);
  const [text, setText] = useState(entries.map((e) => (e.startsWith("+91") ? e.slice(3) : e)).join("\n"));
  const count = text.split(/[\n,;]+/).filter((s) => s.trim()).length;
  return (
    <form action={action} className="panel ed-sec ed-guests"
      onSubmit={(e) => { e.preventDefault(); const data = new FormData(e.currentTarget); startTransition(() => action(data)); }}>
      <h2>Guest list <small>(optional)</small></h2>
      <label className="ed-check"><input type="checkbox" name="on" checked={checked} onChange={(e) => setChecked(e.target.checked)} />
        <span><b>Only people on my guest list can book</b>
          <small>Guests book with the phone number or email you add here. If someone forwards the link or the invite code, it will not work for anyone else.</small></span></label>
      {checked && (
        <label className="field"><span>Phone numbers or emails <small>(one per line, up to 500)</small></span>
          <textarea name="entries" rows={Math.min(12, Math.max(4, count + 1))} value={text} onChange={(e) => setText(e.target.value)}
            placeholder={"98765 43210\nfriend@gmail.com"} />
          <small className="muted">{count} {count === 1 ? "person" : "people"}. Guests must sign in to Tickkut with this same phone number or email.</small>
        </label>
      )}
      {!checked && <input type="hidden" name="entries" value={text} />}
      {state.error && <p className="form-err" role="alert">{state.error}</p>}
      {state.saved && !pending && <p className="ed-ok" role="status">{checked ? `Saved. ${state.count} ${state.count === 1 ? "person" : "people"} can book.` : "Saved. Anyone with the link (and the code, if set) can book."}</p>}
      <div><button className="btn" disabled={pending}>{pending ? "Saving…" : "Save guest list"}</button></div>
    </form>
  );
}
