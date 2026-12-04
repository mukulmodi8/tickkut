"use client";
import Link from "next/link";
import { useEffect, useLayoutEffect, useRef, useState } from "react";

/** "Book now: <event>" with the event name rolling in letter by letter every few seconds.
 *  It only names events that are really listed (the ones passed in), and hides itself with fewer than 2. */
export default function RotatingLine({ items }: { items: { title: string; href: string }[] }) {
  const [i, setI] = useState(0);
  const [phase, setPhase] = useState<"in" | "out">("in");
  const box = useRef<HTMLAnchorElement>(null);
  const word = useRef<HTMLSpanElement>(null);
  const n = items.length;
  const cur = items[i % Math.max(n, 1)];

  useEffect(() => {
    if (n < 2 || matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    let t2: ReturnType<typeof setTimeout>;
    const t = setInterval(() => {
      setPhase("out");
      t2 = setTimeout(() => { setI((x) => (x + 1) % n); setPhase("in"); }, 260);
    }, 2800);
    return () => { clearInterval(t); clearTimeout(t2); };
  }, [n]);

  // the yellow box animates its width to fit each new name
  useLayoutEffect(() => {
    const b = box.current, w = word.current;
    if (!b || !w) return;
    const fit = () => {
      const pad = parseFloat(getComputedStyle(b).paddingLeft) * 2;
      const label = b.previousElementSibling as HTMLElement | null;
      const room = (b.parentElement?.clientWidth ?? 9999) - (label?.offsetWidth ?? 0) - 12;
      b.style.width = Math.min(w.scrollWidth + pad, room) + "px";
    };
    fit();
    document.fonts?.ready.then(fit);
  }, [i, cur?.title]);

  if (n < 2 || !cur) return null;
  return (
    <p className="rot">
      <span>Book now:</span>
      <Link ref={box} className="rot-box" href={cur.href}>
        <span ref={word} className={`rot-word ${phase}`} key={`${i}-${phase === "in"}`}>
          {[...cur.title].map((c, k) => <span key={k} style={{ animationDelay: `${k * 18}ms` }}>{c}</span>)}
        </span>
      </Link>
    </p>
  );
}
