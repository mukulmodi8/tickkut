"use client";
import { useRouter } from "next/navigation";
import { useEffect, useState } from "react";

/** Counts down the minutes the seats stay held. At zero it reloads the page, which then shows "time ran out". */
export default function HoldTimer({ until }: { until: string }) {
  const router = useRouter();
  const end = new Date(until).getTime();
  const [left, setLeft] = useState(() => Math.max(0, end - Date.now()));
  useEffect(() => {
    const t = setInterval(() => {
      const l = Math.max(0, end - Date.now());
      setLeft(l);
      if (l === 0) { clearInterval(t); router.refresh(); }
    }, 1000);
    return () => clearInterval(t);
  }, [end, router]);
  const m = Math.floor(left / 60000), s = Math.floor((left % 60000) / 1000);
  return (
    <p className={`hold-timer${left < 120000 ? " low" : ""}`} role="timer" aria-live="off">
      Your spots are held for <b>{m}:{String(s).padStart(2, "0")}</b>
    </p>
  );
}
