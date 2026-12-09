import type { NextConfig } from "next";

const dev = process.env.NODE_ENV !== "production";
const supabase = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";

// Which outside sites a page may load from. Supabase (data + sign-in), Razorpay (payment window), nothing else.
// 'unsafe-inline' scripts are needed by Next.js's own page data; foreign script hosts are still blocked.
// Dev also needs eval and the hot-reload websocket.
const csp = [
  "default-src 'self'",
  `script-src 'self' 'unsafe-inline'${dev ? " 'unsafe-eval'" : ""} https://checkout.razorpay.com`,
  "style-src 'self' 'unsafe-inline'",
  `img-src 'self' data: blob: ${supabase} https://*.razorpay.com`,
  "font-src 'self'",
  `connect-src 'self' ${supabase} ${supabase.replace(/^https:/, "wss:")} https://*.razorpay.com${dev ? " ws: wss:" : ""}`,
  "frame-src https://api.razorpay.com https://checkout.razorpay.com",
  "frame-ancestors 'none'",
  "form-action 'self'",
  "base-uri 'self'",
  "object-src 'none'",
].join("; ");

const nextConfig: NextConfig = {
  poweredByHeader: false,
  reactStrictMode: true,
  // Dev only: lets a phone on the same Wi-Fi open the dev site at http://<this PC's IP>:5500,
  // and a friend open it through a temporary Cloudflare link (https://<random>.trycloudflare.com).
  allowedDevOrigins: ["192.168.*.*", "*.trycloudflare.com"],
  async headers() {
    return [{
      source: "/:path*",
      headers: [
        { key: "Content-Security-Policy", value: csp },
        { key: "X-Frame-Options", value: "DENY" },
        { key: "X-Content-Type-Options", value: "nosniff" },
        { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
        // camera stays allowed on our own pages for the door QR scanner (Door check-in page)
        { key: "Permissions-Policy", value: "camera=(self), microphone=(), geolocation=(), payment=(self \"https://checkout.razorpay.com\")" },
      ],
    }];
  },
};

export default nextConfig;
