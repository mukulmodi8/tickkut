// The one place pages get data from.
// - Supabase keys set (Vercel, or .env.local)  -> real database.
// - No keys and `npm run dev`                  -> sample events from scripts/seed/seed.json (never in a production build).
// - No keys in a production build              -> empty site (no demo mode).
import { cache } from "react";
import { emptySource, type DataSource } from "./source";
import { supabaseConfigured } from "@/lib/supabase/env";

export { supabaseConfigured };

export const getSource = cache(async (): Promise<DataSource> => {
  if (supabaseConfigured()) return (await import("./supabase-source")).supabaseSource;
  if (process.env.NODE_ENV === "development") return (await import("./seed-source")).seedSource;
  return emptySource;
});

export const listEvents = cache(async (city: string) => (await getSource()).listEvents(city));
export const eventBySlug = cache(async (slug: string) => (await (await getSource()).eventBySlug(slug)) ?? eventPreview({ p_slug: slug }));
export const pastEventBySlug = cache(async (slug: string) => (await getSource()).pastEventBySlug(slug));
export const eventByCode = cache(async (code: string) => (await (await getSource()).eventByCode(code)) ?? eventPreview({ p_code: code }));
export const hostPage = cache(async (slug: string) => (await getSource()).hostPage(slug));
/** An event the public cannot see yet (its host is not approved), read as the signed-in visitor: only the owner gets it,
 *  so they can check a new host's events before approving. */
async function eventPreview(args: { p_slug?: string; p_code?: string }) {
  if (!supabaseConfigured()) return null;
  const [{ eventDetail }, { supabaseServer }] = await Promise.all([import("./supabase-source"), import("@/lib/supabase/server")]);
  return eventDetail(args, await supabaseServer());
}

/** The host page as the signed-in visitor sees it: the host themselves and the owner also get a host that is not approved
 *  yet, so they can preview it. Only used when the public read finds nothing. */
export const hostPagePreview = cache(async (slug: string) => {
  if (!supabaseConfigured()) return null;
  const [{ loadHostPage }, { supabaseServer }] = await Promise.all([import("./supabase-source"), import("@/lib/supabase/server")]);
  return loadHostPage(await supabaseServer(), slug);
});
