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
  /** number typed on the booking form last time (not checked by SMS) */
  contactPhone: string | null;
  host: { slug: string; name: string; status: string; city: string } | null;
}

export const currentUser = cache(async (): Promise<Me | null> => {
  if (!supabaseConfigured()) return null;
  const supabase = await supabaseServer();
  // getClaims() checks the sign-in token's signature here (the project uses asymmetric signing keys), without a trip to Supabase Auth.
  const { data } = await supabase.auth.getClaims();
  const c = data?.claims;
  if (!c?.sub) return null;
  const user = { id: c.sub, email: (c.email as string | undefined) ?? null, user_metadata: (c.user_metadata ?? {}) as Record<string, unknown> };
  const [{ data: p }, { data: h }] = await Promise.all([
    supabase.from("profiles").select("full_name, email, phone, phone_verified_at, contact_phone").eq("id", user.id).maybeSingle(),
    supabase.from("hosts").select("slug, public_name, status, city").eq("profile_id", user.id).maybeSingle(),
  ]);
  return {
    id: user.id,
    name: p?.full_name || (user.user_metadata?.full_name as string) || "",
    email: p?.email ?? user.email ?? null,
    phone: p?.phone ?? null,
    phoneVerified: Boolean(p?.phone_verified_at),
    contactPhone: p?.contact_phone ?? null,
    host: h ? { slug: h.slug, name: h.public_name, status: h.status, city: h.city } : null,
  };
});

export { safeNext } from "@/lib/safe-next";
