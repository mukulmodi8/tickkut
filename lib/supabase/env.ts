// The Supabase address and PUBLIC key, read in one place.
// Vercel's Supabase integration fills in NEXT_PUBLIC_SUPABASE_URL + NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY by itself; .env.local
// may still use the older name NEXT_PUBLIC_SUPABASE_ANON_KEY. The integration's key wins, so the key always matches the URL
// it came with. Both are the public key: row-level security in the database protects the data.
// Never use the secret / service_role key here (the integration also adds SUPABASE_SECRET_KEY to Vercel; the site does not read it).
export const SUPABASE_URL = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";
export const SUPABASE_KEY = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY || process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY || "";
export const supabaseConfigured = () => Boolean(SUPABASE_URL && SUPABASE_KEY);
