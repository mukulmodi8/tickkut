import { readFile } from "node:fs/promises";
import path from "node:path";
import { ImageResponse } from "next/og";
import { eventBySlug } from "@/lib/data";
import { longDate, time } from "@/lib/format";
import { placeOf } from "@/lib/seo";
import { SITE } from "@/lib/site";

// The picture WhatsApp, Instagram and Google show when an event link is shared: title, date and place.
export const size = { width: 1200, height: 630 };
export const contentType = "image/png";
export const alt = "Tickkut event";

export default async function Image({ params }: { params: Promise<{ slug: string }> }) {
  const e = await eventBySlug((await params).slug);
  const [c1, c2, c3] = e?.colors ?? ["#9f1239", "#e11d48", "#ffc21a"];
  const when = e?.nextStart ? `${longDate(e.nextStart)} · ${time(e.nextStart)}` : e?.status === "coming_soon" ? "Dates announced soon" : "";
  const where = e ? placeOf(e) : SITE.defaultCity;
  const title = e?.title ?? "Workshops & events";
  const bold = await readFile(path.join(process.cwd(), "assets/og/Poppins-Bold.ttf")); // Poppins, SIL Open Font License
  return new ImageResponse(
    (
      <div style={{ width: "100%", height: "100%", display: "flex", flexDirection: "column", justifyContent: "space-between", padding: 64,
        background: `linear-gradient(120deg, #3b0a14 0%, ${c1} 55%, ${c2} 100%)`, color: "#fff7ef", fontFamily: "Poppins" }}>
        <div style={{ display: "flex", alignItems: "center", gap: 14 }}>
          <div style={{ display: "flex", fontSize: 44, fontWeight: 700, letterSpacing: -1.5 }}>
            <span>tick</span><span style={{ color: "#ffc21a" }}>kut</span>
          </div>
          {e && <div style={{ display: "flex", marginLeft: 18, padding: "6px 16px", borderRadius: 10, background: "rgba(255,255,255,.16)", fontSize: 24 }}>
            {e.kind === "workshop" ? "Workshop" : "Event"} · {e.category}
          </div>}
        </div>
        <div style={{ display: "flex", fontSize: title.length > 40 ? 60 : 76, fontWeight: 700, lineHeight: 1.05, letterSpacing: -2, maxWidth: 1050 }}>{title}</div>
        <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
          {when && <div style={{ display: "flex", fontSize: 36, fontWeight: 700 }}>{when}</div>}
          <div style={{ display: "flex", alignItems: "center", gap: 12, fontSize: 32 }}>
            <div style={{ width: 14, height: 14, borderRadius: 3, background: c3 }} />
            <span>{where}</span>
          </div>
        </div>
      </div>
    ),
    { ...size, fonts: [{ name: "Poppins", data: bold, weight: 700, style: "normal" }] },
  );
}
