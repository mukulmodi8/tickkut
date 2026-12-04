"use server";
import { revalidatePath } from "next/cache";
import { currentUser } from "@/lib/auth";
import { SITE } from "@/lib/site";
import { supabaseServer } from "@/lib/supabase/server";

export type InterestResult = { ok: true } | { ok: false; error: "sign_in" | "failed" };

/** Saves "I'm interested" with the consent tick, the exact consent words and their version (proof under the DPDP Act). */
export async function registerInterest(eventId: string, similar: boolean, path: string): Promise<InterestResult> {
  if (!(await currentUser())) return { ok: false, error: "sign_in" };
  const { error } = await (await supabaseServer()).rpc("register_interest", {
    p_event: eventId, p_consent_similar: similar,
    p_consent_text: similar ? SITE.interestConsentText : "", p_consent_version: SITE.interestConsentVersion,
  });
  if (error) return { ok: false, error: "failed" };
  if (path.startsWith("/")) revalidatePath(path);
  return { ok: true };
}
