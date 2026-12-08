"use client";
// Supabase in the browser (the sign-in form). Uses the public anon key only; row-level security protects the data.
import { createBrowserClient } from "@supabase/ssr";
import { SUPABASE_KEY, SUPABASE_URL, supabaseConfigured } from "./env";

let client: ReturnType<typeof createBrowserClient> | undefined;

export function supabaseBrowser() {
  client ??= createBrowserClient(SUPABASE_URL, SUPABASE_KEY);
  return client;
}

export const supabaseReady = supabaseConfigured();
