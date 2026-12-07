import type { MetadataRoute } from "next";
import { SITE } from "@/lib/site";

// Private pages (accounts, bookings, payments, host tools) stay out of search engines.
export default function robots(): MetadataRoute.Robots {
  return {
    rules: { userAgent: "*", allow: "/", disallow: ["/host", "/account", "/bookings", "/checkout", "/signin", "/auth", "/dev", "/admin"] },
    sitemap: `${SITE.url}/sitemap.xml`,
  };
}
