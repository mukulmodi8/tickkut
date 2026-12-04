"use server";
import { supabaseConfigured } from "@/lib/data";
import { supabaseServer } from "@/lib/supabase/server";
import { ENQUIRY_CONSENT } from "@/lib/site";

export type EnquiryState = { ok?: boolean; error?: string };

const MESSAGES: Record<string, string> = {
  contact_required: "Please give a mobile number or an email so we can reply.",
  bad_phone: "Please enter a 10-digit mobile number.",
  bad_email: "That email does not look right.",
  bad_input: "Please fill in your name and what you host.",
  too_many: "We already have your enquiry. We will get back to you soon.",
};

/** Saves an enquiry from someone in a city that is not live yet. Anyone can send one (no sign-in needed). */
export async function submitEnquiry(_prev: EnquiryState, form: FormData): Promise<EnquiryState> {
  if (!supabaseConfigured()) return { error: "Enquiries switch on once the site is connected." };
  const get = (k: string) => String(form.get(k) ?? "").trim();
  if (get("website")) return { ok: true }; // a hidden field only bots fill in
  const { error } = await (await supabaseServer()).rpc("submit_enquiry", {
    p_city: get("city"), p_name: get("name"), p_phone: get("phone"), p_email: get("email"),
    p_hosts_what: get("what"), p_message: get("message"), p_consent_text: ENQUIRY_CONSENT,
  });
  if (error) {
    const code = Object.keys(MESSAGES).find((k) => error.message.includes(k));
    return { error: code ? MESSAGES[code] : "Something went wrong. Please try again." };
  }
  return { ok: true };
}
