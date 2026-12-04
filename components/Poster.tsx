import { useId } from "react";
import type { EventSummary } from "@/lib/types";

// Generated cover art for events without an uploaded poster. Same event = same picture every time.
function rng(seed: string) {
  let h = 2166136261;
  for (const c of seed) h = Math.imul(h ^ c.charCodeAt(0), 16777619);
  return () => ((h = Math.imul(h ^ (h >>> 15), 2246822507) ^ Math.imul(h ^ (h >>> 13), 3266489909)) >>> 0) / 4294967296;
}

function lines(title: string) {
  const out: string[] = [];
  let cur = "";
  for (const w of title.split(" ")) {
    if (cur && (cur + " " + w).length > 11) { out.push(cur); cur = w; } else cur = (cur + " " + w).trim();
  }
  if (cur) out.push(cur);
  return out;
}

type Props = Pick<EventSummary, "id" | "title" | "kind" | "colors" | "posterUrl">;

export function PosterArt({ id, title, kind, colors, posterUrl }: Props) {
  const gid = useId().replace(/:/g, "");
  if (posterUrl) {
    // eslint-disable-next-line @next/next/no-img-element
    return <img src={posterUrl} alt={`Poster for ${title}`} loading="lazy" decoding="async" />;
  }
  const [c1, c2, c3] = colors;
  const r = rng(id);
  const motif = Math.floor(r() * 3);
  const dots = Array.from({ length: 6 }, (_, i) => (
    <circle key={i} cx={Math.round(r() * 300)} cy={Math.round(r() * 300)} r={20 + Math.round(r() * 70)} fill={c3} opacity={(0.05 + r() * 0.12).toFixed(2)} />
  ));
  const ls = lines(title);
  const fs = ls.length >= 3 ? 30 : ls.some((l) => l.length > 9) ? 32 : 38;
  // the last line stays above the date/price strip that cards lay over the bottom fifth
  const startY = 268 - (ls.length - 1) * fs * 1.04;
  const label = kind === "workshop" ? "WORKSHOP" : "EVENT";
  const font = { fontFamily: "var(--font-body)" };
  return (
    <svg viewBox="0 0 300 375" preserveAspectRatio="xMidYMid slice" role="img" aria-label={`Cover art for ${title}`}>
      <defs>
        <linearGradient id={gid} x1="0" y1="0" x2="1" y2="1"><stop offset="0" stopColor={c1} /><stop offset="1" stopColor={c2} /></linearGradient>
      </defs>
      <rect width="300" height="375" fill={`url(#${gid})`} />
      {dots}
      <g transform="translate(0 -22)">
        {motif === 0 && <><circle cx="150" cy="150" r="82" fill="none" stroke={c3} strokeWidth="3" opacity=".8" /><circle cx="150" cy="150" r="48" fill={c3} opacity=".9" /></>}
        {motif === 1 && <><path d="M150 62L236 214H64z" fill="none" stroke={c3} strokeWidth="3" opacity=".85" /><path d="M150 112L196 190H104z" fill={c3} opacity=".9" /></>}
        {motif === 2 && <>
          {Array.from({ length: 12 }, (_, i) => { const a = (i * Math.PI) / 6; return <line key={i} x1="150" y1="150" x2={(150 + Math.cos(a) * 100).toFixed(1)} y2={(150 + Math.sin(a) * 100).toFixed(1)} stroke={c3} strokeWidth="3" opacity=".7" />; })}
          <circle cx="150" cy="150" r="30" fill={c3} />
        </>}
      </g>
      <rect y="212" width="300" height="163" fill="#2a0508" opacity=".32" />
      {ls.map((l, i) => (
        <text key={i} x="150" y={(startY + i * fs * 1.04).toFixed(0)} textAnchor="middle" style={font} fontWeight="700" fontSize={fs} fill="#fff" letterSpacing="-1">{l.toUpperCase()}</text>
      ))}
      <rect x="14" y="14" width={label.length * 10 + 20} height="24" rx="5" fill="#ffc21a" />
      <text x="24" y="30" style={font} fontWeight="700" fontSize="11" fill="#2b0d12" letterSpacing="1">{label}</text>
    </svg>
  );
}
