import { readFile } from "node:fs/promises";
import path from "node:path";
import { ImageResponse } from "next/og";
import { logoFont, ogLogo } from "@/lib/og-logo";
import { eventByCode } from "@/lib/data";
import { longDate, time } from "@/lib/format";
import { placeOf } from "@/lib/seo";
import { SITE } from "@/lib/site";

const SITE_HOST = SITE.url.replace(/^https?:\/\//, "");

// "I'm going!" story card (1080x1920) a guest can save or share after booking: /e/<code>/going?at=<date of their booking>.
// One picture per event and date, never the guest's name, entry code or full address, so it is safe to post publicly.
// Link-only events leave their link off the card, so a guest's post does not spread a private invite.
export async function GET(request: Request, { params }: { params: Promise<{ code: string }> }) {
  const code = (await params).code;
  const e = /^[a-z0-9]{6,12}$/.test(code) ? await eventByCode(code) : null;
  if (!e) return new Response("Not found", { status: 404 });
  const at = new URL(request.url).searchParams.get("at");
  const start = e.sessions.find((s) => s.startsAt === at)?.startsAt ?? e.nextStart ?? null;
  const [c1, c2, c3] = e.colors;
  const bold = await readFile(path.join(process.cwd(), "assets/og/Poppins-Bold.ttf")); // Poppins, SIL Open Font License
  const titleSize = e.title.length > 48 ? 76 : e.title.length > 26 ? 92 : 112;
  return new ImageResponse(
    (
      <div style={{ width: "100%", height: "100%", display: "flex", flexDirection: "column", justifyContent: "space-between",
        padding: "120px 84px 110px", background: `linear-gradient(160deg, #3b0a14 0%, ${c1} 50%, ${c2} 100%)`, color: "#fff7ef", fontFamily: "Poppins" }}>
        {await ogLogo(64)}
        <div style={{ display: "flex", flexDirection: "column", gap: 44 }}>
          <div style={{ display: "flex", fontSize: 150, fontWeight: 700, lineHeight: 1, letterSpacing: -5, color: "#ffc21a" }}>I&apos;m going!</div>
          <div style={{ display: "flex", flexDirection: "column", gap: 34, padding: "56px 56px 60px", borderRadius: 44,
            background: "rgba(255,247,239,.12)", border: "3px solid rgba(255,247,239,.35)" }}>
            <div style={{ display: "flex", alignSelf: "flex-start", padding: "10px 26px", borderRadius: 16, background: "rgba(255,247,239,.18)", fontSize: 34 }}>
              {e.kind === "workshop" ? "Workshop" : "Event"} · {e.category}
            </div>
            <div style={{ display: "flex", fontSize: titleSize, fontWeight: 700, lineHeight: 1.05, letterSpacing: -3 }}>{e.title}</div>
            {start && <div style={{ display: "flex", fontSize: 52, fontWeight: 700 }}>{longDate(start)}</div>}
            {start && <div style={{ display: "flex", fontSize: 48, marginTop: -18 }}>{time(start)}</div>}
            <div style={{ display: "flex", alignItems: "center", gap: 20, fontSize: 46 }}>
              <div style={{ width: 26, height: 26, borderRadius: 6, background: c3 }} />
              <span>{placeOf(e)}</span>
            </div>
            <div style={{ display: "flex", fontSize: 38, opacity: 0.85 }}>by {e.host.name}</div>
          </div>
        </div>
        <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
          <div style={{ display: "flex", fontSize: 40, opacity: 0.85 }}>{e.privacy === "public" ? "Book your spot" : "Workshops & events near you"}</div>
          <div style={{ display: "flex", fontSize: 54, fontWeight: 700 }}>{e.privacy === "public" ? `${SITE_HOST}/e/${e.code}` : SITE_HOST}</div>
        </div>
      </div>
    ),
    { width: 1080, height: 1920, fonts: [{ name: "Poppins", data: bold, weight: 700, style: "normal" }, await logoFont()],
      headers: { "Cache-Control": "public, max-age=600, s-maxage=600" } },
  );
}
