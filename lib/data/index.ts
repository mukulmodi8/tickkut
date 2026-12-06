// The one place pages get data from.
// - Supabase keys set (Vercel, or .env.local)  -> real database.
// - No keys and `npm run dev`                  -> sample events from scripts/seed/seed.json (never in a production build).
// - No keys in a production build              -> empty site (no demo mode).
import { cache } from "react";
import { emptySource, type DataSource } from "./source";

export function supabaseConfigured() {
  return Boolean(process.env.NEXT_PUBLIC_SUPABASE_URL && process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY);
}

export const getSource = cache(async (): Promise<DataSource> => {
  if (supabaseConfigured()) return (await import("./supabase-source")).supabaseSource;
  if (process.env.NODE_ENV === "development") return (await import("./seed-source")).seedSource;
  return emptySource;
});

export const listEvents = cache(async (city: string) => (await getSource()).listEvents(city));
export const eventBySlug = cache(async (slug: string) => (await getSource()).eventBySlug(slug));
export const pastEventBySlug = cache(async (slug: string) => (await getSource()).pastEventBySlug(slug));
export const eventByCode = cache(async (code: string) => (await getSource()).eventByCode(code));
export const hostPage = cache(async (slug: string) => (await getSource()).hostPage(slug));
