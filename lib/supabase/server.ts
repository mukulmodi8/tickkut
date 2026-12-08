// Supabase for server code (pages, server actions, route handlers), signed in as the visitor.
// The session lives in cookies that Supabase sets; proxy.ts keeps them fresh.
import { createServerClient } from "@supabase/ssr";
import { cookies } from "next/headers";
import { SUPABASE_KEY, SUPABASE_URL } from "./env";

export async function supabaseServer() {
  const jar = await cookies();
  return createServerClient(SUPABASE_URL, SUPABASE_KEY, {
    cookies: {
      getAll: () => jar.getAll(),
      setAll(list) {
        // Pages cannot set cookies (only actions and route handlers can); proxy.ts refreshes them instead.
        try { list.forEach(({ name, value, options }) => jar.set(name, value, options)); } catch { /* read-only here */ }
      },
    },
  });
}
