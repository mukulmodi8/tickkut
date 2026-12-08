import type { MetadataRoute } from "next";
import { SITE } from "@/lib/site";

// Private pages (accounts, bookings, payments, host tools) stay out of search engines.
export default function robots(): MetadataRoute.Robots {
  if (SITE.demo) return { rules: { userAgent: "*", disallow: "/" } }; // the demo copy stays out of search engines
  return {
    rules: { userAgent: "*", allow: "/", disallow: ["/host", "/account", "/bookings", "/checkout", "/signin", "/auth", "/admin"] },
    sitemap: `${SITE.url}/sitemap.xml`,
  };
}
