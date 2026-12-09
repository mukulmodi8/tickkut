import type { Metadata, Viewport } from "next";
import { cookies } from "next/headers";
import { Bricolage_Grotesque, Plus_Jakarta_Sans } from "next/font/google";
import Footer from "@/components/Footer";
import Header from "@/components/Header";
import { currentUser } from "@/lib/auth";
import { currentCity } from "@/lib/city";
import { getSource } from "@/lib/data";
import { SITE } from "@/lib/site";
import "@/styles/tokens.css";
import "@/styles/base.css";
import "@/styles/chrome.css";
import "@/styles/home.css";
import "@/styles/event.css";
import "@/styles/fx.css";
import "@/styles/policy.css";
import "@/styles/booking.css";
import "@/styles/auth.css";
import "@/styles/host.css";

const bricolage = Bricolage_Grotesque({ subsets: ["latin"], weight: ["600", "800"], variable: "--font-bricolage", display: "swap" });
const jakarta = Plus_Jakarta_Sans({ subsets: ["latin"], weight: ["400", "500", "600", "700", "800"], variable: "--font-jakarta", display: "swap" });

export const metadata: Metadata = {
  metadataBase: new URL(SITE.url),
  title: { default: "Tickkut – Book workshops, experiences & local events", template: "%s · Tickkut" },
  description: "Discover and book workshops, experiences and local events near you, or host your own.",
  ...(SITE.demo ? { robots: { index: false, follow: false } } : {}),
};

export const viewport: Viewport = {
  themeColor: [
    { media: "(prefers-color-scheme: light)", color: "#3b0a14" },
    { media: "(prefers-color-scheme: dark)", color: "#12050a" },
  ],
};

export default async function RootLayout({ children }: { children: React.ReactNode }) {
  const [city, source, me, jar] = await Promise.all([currentCity(), getSource(), currentUser(), cookies()]);
  const theme = jar.get("theme")?.value;   // "light" | "dark" from the top-bar button; none = follow the device
  return (
    <html lang="en-IN" className={`${bricolage.variable} ${jakarta.variable}`} data-theme={theme === "light" || theme === "dark" ? theme : undefined}>
      <body>
        {SITE.demo && <div className="demo-bar" role="note"><b>Demo site.</b> Sample events for trying Tickkut. Bookings are not real and payments use Razorpay test mode, so no money moves.</div>}
        <Header city={city} live={source.kind === "supabase"} me={me ? { name: me.name || me.email || "Account", isHost: Boolean(me.host) } : null} />
        <main id="main">{children}</main>
        <Footer devSeed={source.kind === "seed"} />
      </body>
    </html>
  );
}
