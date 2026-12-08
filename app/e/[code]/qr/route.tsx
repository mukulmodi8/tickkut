import { readFile } from "node:fs/promises";
import path from "node:path";
import { ImageResponse } from "next/og";
import { logoFont, ogLogo } from "@/lib/og-logo";
import QRCode from "qrcode";
import { eventByCode } from "@/lib/data";
import { longDate, time } from "@/lib/format";
import { SITE } from "@/lib/site";

// Printable "Scan to book" poster (1080x1350) a host can download or share: /e/<code>/qr.
// The QR opens tickkut.com/e/<code>, which forwards public events to their full page.
// It shows only what the event page already shows, so anyone with the code may fetch it.
export async function GET(_request: Request, { params }: { params: Promise<{ code: string }> }) {
  const code = (await params).code;
  const e = /^[a-z0-9]{6,12}$/.test(code) ? await eventByCode(code) : null;
  if (!e) return new Response("Not found", { status: 404 });
  const link = `${SITE.url}/e/${e.code}`;
  const svg = await QRCode.toString(link, { type: "svg", margin: 0, errorCorrectionLevel: "M", color: { dark: "#1c0a10", light: "#ffffff" } });
  const qr = `data:image/svg+xml;base64,${Buffer.from(svg).toString("base64")}`;
  const start = e.nextStart ?? null;
  const [c1, c2] = e.colors;
  const bold = await readFile(path.join(process.cwd(), "assets/og/Poppins-Bold.ttf")); // Poppins, SIL Open Font License
  const titleSize = e.title.length > 48 ? 52 : e.title.length > 26 ? 62 : 74;
  return new ImageResponse(
    (
      <div style={{ width: "100%", height: "100%", display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "space-between",
        padding: "70px 80px 64px", background: `linear-gradient(160deg, #3b0a14 0%, ${c1} 55%, ${c2} 100%)`, color: "#fff7ef", fontFamily: "Poppins" }}>
        {await ogLogo(56)}
        <div style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 18, textAlign: "center" }}>
          <div style={{ display: "flex", fontSize: titleSize, fontWeight: 700, lineHeight: 1.08, letterSpacing: -2, justifyContent: "center" }}>{e.title}</div>
          {start && <div style={{ display: "flex", fontSize: 38, opacity: 0.9 }}>{longDate(start)} · {time(start)}</div>}
        </div>
        <div style={{ display: "flex", padding: 34, borderRadius: 40, background: "#ffffff" }}>
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src={qr} width={520} height={520} alt="" />
        </div>
        <div style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 8 }}>
          <div style={{ display: "flex", fontSize: 64, fontWeight: 700, color: "#ffc21a", letterSpacing: -2 }}>Scan to book</div>
          <div style={{ display: "flex", fontSize: 36, opacity: 0.9 }}>{`${SITE.url.replace(/^https?:\/\//, "")}/e/${e.code}`}</div>
        </div>
      </div>
    ),
    { width: 1080, height: 1350, fonts: [{ name: "Poppins", data: bold, weight: 700, style: "normal" }, await logoFont()],
      headers: { "Cache-Control": "public, max-age=600, s-maxage=600" } },
  );
}
