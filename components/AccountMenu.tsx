"use client";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { useEffect, useRef, useState } from "react";

/** The signed-in button ("M · Welcome, Mukul") opens a small menu: account, bookings, the host link, sign out.
 *  On phones this is where the host link lives (the header has no room for it). */
export default function AccountMenu({ name, host }: { name: string; host: { href: string; label: string } }) {
  const [open, setOpen] = useState(false);
  const box = useRef<HTMLDivElement>(null);
  const path = usePathname();

  useEffect(() => setOpen(false), [path]);
  useEffect(() => {
    if (!open) return;
    const away = (e: PointerEvent) => { if (!box.current?.contains(e.target as Node)) setOpen(false); };
    const esc = (e: KeyboardEvent) => { if (e.key === "Escape") setOpen(false); };
    document.addEventListener("pointerdown", away);
    document.addEventListener("keydown", esc);
    return () => { document.removeEventListener("pointerdown", away); document.removeEventListener("keydown", esc); };
  }, [open]);

  return (
    <div className="acct" ref={box}>
      <button type="button" className="signin me" aria-label={`Welcome, ${name.split(/[\s@]/)[0]}: account menu`} aria-haspopup="menu" aria-expanded={open} onClick={() => setOpen((o) => !o)}>
        <span className="me-av" aria-hidden="true">{(name.trim()[0] || "?").toUpperCase()}</span>
        <span className="me-txt"><small>Welcome,</small>{name.split(/[\s@]/)[0]}</span>
      </button>
      {open && (
        <div className="acct-menu" role="menu">
          <Link role="menuitem" href="/account">Your account</Link>
          <Link role="menuitem" href="/bookings">My bookings</Link>
          <hr />
          <Link role="menuitem" href={host.href}>{host.label}</Link>
          <hr />
          <form action="/auth/signout" method="post"><button role="menuitem" type="submit">Sign out</button></form>
        </div>
      )}
    </div>
  );
}
