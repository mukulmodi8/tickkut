import { readFile } from "node:fs/promises";
import path from "node:path";

// The header logo (white pouch + "tickkut" in Bricolage Grotesque ExtraBold, all white) for next/og pictures.
// Same proportions as .logo in styles/chrome.css: pouch 1.48x the text size, gap 0.3x.
const asset = (f: string) => readFile(path.join(process.cwd(), "assets/og", f));

/** Font entry to add to ImageResponse's fonts list (Bricolage Grotesque, SIL Open Font License). */
export async function logoFont() {
  return { name: "Bricolage", data: await asset("BricolageGrotesque-ExtraBold.woff"), weight: 800 as const, style: "normal" as const };
}

/** Pouch + wordmark at the given text size in px. */
export async function ogLogo(size: number) {
  const pouch = `data:image/svg+xml;base64,${(await asset("pouch-white.svg")).toString("base64")}`;
  const h = Math.round(size * 1.48);
  return (
    <div style={{ display: "flex", alignItems: "center", gap: Math.round(size * 0.3), color: "#ffffff" }}>
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src={pouch} width={Math.round((h * 260) / 240)} height={h} alt="" />
      <span style={{ fontFamily: "Bricolage", fontWeight: 800, fontSize: size, letterSpacing: -0.03 * size, lineHeight: 1 }}>tickkut</span>
    </div>
  );
}
