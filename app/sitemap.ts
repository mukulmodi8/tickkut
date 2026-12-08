import type { MetadataRoute } from "next";
import { POLICIES } from "@/content/policies";
import { listEvents } from "@/lib/data";
import { CITY_INFO, CITY_VIEWS, slugify, strongCategories, viewOfKind } from "@/lib/seo";
import { SITE } from "@/lib/site";

// Public pages only. Link-only and approval events never appear (listEvents returns public events, and we check again).
export const revalidate = 3600;

export default async function sitemap(): Promise<MetadataRoute.Sitemap> {
  if (SITE.demo) return [];
  const u = (p: string) => new URL(p, SITE.url).toString();
  const now = new Date();
  const out: MetadataRoute.Sitemap = [
    { url: u("/"), lastModified: now, changeFrequency: "daily", priority: 1 },
    { url: u("/for-hosts"), changeFrequency: "monthly", priority: 0.5 },
    ...POLICIES.filter((p) => p.slug !== "host-terms").map((p) => ({ url: u(`/policies/${p.slug}`), changeFrequency: "yearly" as const, priority: 0.2 })),
  ];
  const hosts = new Set<string>();
  for (const city of SITE.liveCities.filter((c) => CITY_INFO[c])) {
    const base = `/${slugify(city)}`;
    const events = (await listEvents(city)).filter((e) => e.privacy === "public");
    out.push({ url: u(base), lastModified: now, changeFrequency: "daily", priority: 0.9 });
    for (const v of Object.keys(CITY_VIEWS)) out.push({ url: u(`${base}/${v}`), lastModified: now, changeFrequency: "daily", priority: 0.8 });
    for (const c of strongCategories(events)) out.push({ url: u(`${base}/${viewOfKind(c.kind)}/${slugify(c.name)}`), lastModified: now, changeFrequency: "daily", priority: 0.7 });
    for (const e of events) {
      out.push({ url: u(`/events/${e.slug}`), changeFrequency: "weekly", priority: 0.8 });
      hosts.add(e.host.slug);
    }
  }
  for (const h of hosts) out.push({ url: u(`/h/${h}`), changeFrequency: "weekly", priority: 0.5 });
  return out;
}
