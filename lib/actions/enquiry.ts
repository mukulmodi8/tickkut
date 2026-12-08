"use server";
import { supabaseConfigured } from "@/lib/data";
import { sendEnquiryNotification } from "@/lib/email";
import { supabaseServer } from "@/lib/supabase/server";
import { ENQUIRY_CONSENT } from "@/lib/site";

export type EnquiryState = { ok?: boolean; error?: string };

const MESSAGES: Record<string, string> = {
  phone_required: "Please give your mobile number so we can call or WhatsApp you.",
  bad_phone: "Please enter a 10-digit mobile number.",
  plan_required: "Please tell us a little about what you are planning.",
  bad_email: "That email does not look right.",
  bad_input: "Please fill in your name and what you host.",
  too_many: "We already have your enquiry. We will get back to you soon.",
};

/** Saves an enquiry from someone in a city that is not live yet. Anyone can send one (no sign-in needed). */
export async function submitEnquiry(_prev: EnquiryState, form: FormData): Promise<EnquiryState> {
  if (!supabaseConfigured()) return { error: "Enquiries switch on once the site is connected." };
  const get = (k: string) => String(form.get(k) ?? "").trim();
  if (get("website")) return { ok: true }; // a hidden field only bots fill in
  const city = get("city"), name = get("name"), phone = get("phone"), email = get("email"), what = get("what"), message = get("message");
  const { error } = await (await supabaseServer()).rpc("submit_enquiry", {
    p_city: city, p_name: name, p_phone: phone, p_email: email,
    p_hosts_what: what, p_message: message, p_consent_text: ENQUIRY_CONSENT,
  });
  if (error) {
    const code = Object.keys(MESSAGES).find((k) => error.message.includes(k));
    return { error: code ? MESSAGES[code] : "Something went wrong. Please try again." };
  }
  try {
    await sendEnquiryNotification({ city, name, phone, email, what, message });
  } catch (err) {
    // The enquiry is already saved in Supabase; log email failures without blocking the visitor's confirmation.
    console.error("Enquiry notification failed:", err);
  }
  return { ok: true };
}
