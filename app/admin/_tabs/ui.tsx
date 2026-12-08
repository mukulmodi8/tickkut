// Small building blocks shared by the owner page tabs.
import type { ReactNode } from "react";
import type { AdminTab } from "@/lib/admin";

/** Hidden fields so an action returns to the same tab and search. */
export function Back({ tab, q, f }: { tab: AdminTab; q?: string; f?: string }) {
  return (
    <>
      <input type="hidden" name="tab" value={tab} />
      {q ? <input type="hidden" name="q" value={q} /> : null}
      {f ? <input type="hidden" name="f" value={f} /> : null}
    </>
  );
}

/** The "I'm sure" tick that risky buttons need (checked again on the server). Not required by the browser when the
 *  same form also has a safe button (e.g. "Save phone" next to "Remove phone"). */
export function Sure({ label = "I'm sure", required = true }: { label?: string; required?: boolean }) {
  return (
    <label className="adm-sure"><input type="checkbox" name="sure" required={required} /> {label}</label>
  );
}

/** A search box that reloads the tab with ?q=. */
export function Search({ tab, q, placeholder, children }: { tab: AdminTab; q?: string; placeholder: string; children?: ReactNode }) {
  return (
    <form method="get" action="/admin" className="adm-search">
      <input type="hidden" name="tab" value={tab} />
      <input type="search" name="q" defaultValue={q} placeholder={placeholder} aria-label={placeholder} />
      <button className="btn small">Search</button>
      {children}
    </form>
  );
}

export function Empty({ children }: { children: ReactNode }) {
  return <p className="muted adm-empty">{children}</p>;
}

/** Opens and closes without JavaScript. */
export function Fold({ title, children, open }: { title: ReactNode; children: ReactNode; open?: boolean }) {
  return (
    <details className="adm-fold" open={open}>
      <summary>{title}</summary>
      <div className="adm-fold-in">{children}</div>
    </details>
  );
}
