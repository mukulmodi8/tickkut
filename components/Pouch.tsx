import { useId } from "react";

// The Tickkut pouch mark, drawn in SVG (same drawing as brand/tickkut-favicon.svg).
// "white" = reversed purse for dark backgrounds (header). "pink" = main purse for light backgrounds.
const TICKET = "M-20 -130H20A7 7 0 0 1 27 -123V-7A7 7 0 0 1 20 0H-20A7 7 0 0 1 -27 -7V-123A7 7 0 0 1 -20 -130Z";
const BARS: [number, number][] = [[-17, 3], [-12, 2], [-8, 4], [-2, 2], [2, 3], [7, 2], [11, 4]];

function Barcode() {
  return <>{BARS.map(([x, w]) => <rect key={x} x={x} y={-40} width={w} height={20} fill="#2b0d12" opacity=".8" />)}</>;
}

export default function Pouch({ variant = "white", className }: { variant?: "white" | "pink"; className?: string }) {
  const id = useId().replace(/:/g, "");
  const white = variant === "white";
  const [body, gold, above, tk] = ["body", "gold", "above", "tk"].map((n) => `${n}${id}`);
  return (
    <svg className={className} viewBox="0 0 260 240" aria-hidden="true" focusable="false">
      <defs>
        <linearGradient id={body} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor={white ? "#ffffff" : "#f43f5e"} />
          <stop offset="1" stopColor={white ? "#eadfd8" : "#9f1239"} />
        </linearGradient>
        <linearGradient id={gold} x1="0" y1="0" x2="1" y2="1">
          <stop offset="0" stopColor="#ffd84d" />
          <stop offset="1" stopColor="#ffab00" />
        </linearGradient>
        <clipPath id={above}><path d="M0 0H260V124H224Q163 174 102 124H0Z" /></clipPath>
        <clipPath id={tk}><path d={TICKET} /></clipPath>
      </defs>
      <ellipse cx="130" cy="226" rx="94" ry="9" fill="#000" opacity=".12" />
      <rect x="28" y="112" width="204" height="108" rx="15" fill={`url(#${body})`} {...(white ? { stroke: "#e6d6cc", strokeWidth: 2.5 } : {})} />
      <rect x="36" y="150" width="9" height="56" rx="4.5" fill="#fff" opacity={white ? 0.7 : 0.13} />
      <path d="M28 214H232" stroke={white ? "#cbb8ae" : "#6d0f2a"} strokeWidth="3" opacity={white ? 0.5 : 0.35} />
      <path d="M28 138V127A15 15 0 0 1 43 112H217A15 15 0 0 1 232 127V138Z" fill={white ? "#e11d48" : "#7f1230"} />
      <path d="M40 121.5H96" stroke="#ffc21a" strokeWidth="4" strokeDasharray="4 4" fill="none" />
      <path d="M42 126.5H96" stroke="#ffd84d" strokeWidth="4" strokeDasharray="4 4" fill="none" />
      <path d="M40 124H96" stroke="#2a0508" strokeWidth="1.2" opacity=".55" fill="none" />
      <path d="M102 124Q163 62 224 124Q163 174 102 124Z" fill="#1a0306" />
      <path d="M102 124Q163 62 224 124" fill="none" stroke="#ffc21a" strokeWidth="6.5" strokeDasharray="4 3.2" />
      <g clipPath={`url(#${above})`}>
        <g transform="translate(143 160) rotate(-14)">
          <path d={TICKET} fill="#fffaf5" stroke="#cfa99b" strokeWidth="2.4" />
          <g clipPath={`url(#${tk})`}>
            <rect x="-27" y="-130" width="54" height="9" fill="#e11d48" />
            <g transform="translate(-13 -113) scale(.8)">
              <path d="M5 27l10 11 19-25" fill="none" stroke="#e11d48" strokeWidth="7.5" strokeLinecap="round" strokeLinejoin="round" />
            </g>
            <path d="M-21 -52H21" stroke="#e11d48" strokeWidth="2.4" strokeDasharray="4.5 3.5" fill="none" />
            <Barcode />
          </g>
        </g>
        <g transform="translate(184 162) rotate(11)">
          <path d={TICKET} fill={`url(#${gold})`} />
          <g clipPath={`url(#${tk})`}>
            <rect x="-27" y="-130" width="54" height="9" fill="#2b0d12" opacity=".85" />
            <polygon points="0,-109 4.4,-98.1 16.2,-97.3 7.1,-89.7 10,-78.2 0,-84.5 -10,-78.2 -7.1,-89.7 -16.2,-97.3 -4.4,-98.1" fill="#e11d48" />
            <path d="M-21 -52H21" stroke="#7f1230" strokeWidth="2.4" strokeDasharray="4.5 3.5" fill="none" />
            <Barcode />
          </g>
        </g>
      </g>
      <path d="M102 124Q163 174 224 124" fill="none" stroke="#ffc21a" strokeWidth="6.5" strokeDasharray="4 3.2" />
      <rect x="89" y="114" width="26" height="20" rx="6" fill={`url(#${gold})`} />
      <rect x="94" y="119" width="16" height="10" rx="3" fill="#a05a00" opacity=".35" />
      <rect x="94" y="132" width="16" height="32" rx="8" fill={`url(#${gold})`} />
      <circle cx="102" cy="141" r="3.4" fill="#7f1230" />
    </svg>
  );
}
