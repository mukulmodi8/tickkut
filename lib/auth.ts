// Who is signed in, for server pages. Returns null when nobody is (or Supabase is not connected yet).
import { cache } from "react";
import { supabaseConfigured } from "@/lib/data";
import { supabaseServer } from "@/lib/supabase/server";

export interface Me {
  id: string;
  name: string;
  email: string | null;
  /** +91... once confirmed with an SMS code */
  phone: string | null;
  phoneVerified: boolean;
  host: { slug: string; name: string; status: string; city: string } | null;
}

export const currentUser = cache(async (): Promise<Me | null> => {
  if (!supabaseConfigured()) return null;
  const supabase = await supabaseServer();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return null;
  const [{ data: p }, { data: h }] = await Promise.all([
    supabase.from("profiles").select("full_name, email, phone, phone_verified_at").eq("id", user.id).maybeSingle(),
    supabase.from("hosts").select("slug, public_name, status, city").eq("profile_id", user.id).maybeSingle(),
  ]);
  return {
    id: user.id,
    name: p?.full_name || (user.user_metadata?.full_name as string) || "",
    email: p?.email ?? user.email ?? null,
    phone: p?.phone ?? null,
    phoneVerified: Boolean(p?.phone_verified_at),
    host: h ? { slug: h.slug, name: h.public_name, status: h.status, city: h.city } : null,
  };
});

/** Only allow going back to a page on this site after sign-in (never to another website).
 *  Tabs, line breaks and backslashes are refused too: browsers drop or flip them, so "/<tab>/evil.com" would become "//evil.com". */
export function safeNext(next: string | undefined, fallback = "/") {
  return next && next.startsWith("/") && !next.startsWith("//") && !/[\x00-\x1f\x7f\\]/.test(next) ? next : fallback;
}
