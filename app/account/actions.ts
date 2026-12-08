"use server";
import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { currentUser } from "@/lib/auth";
import { instagramHandle } from "@/lib/instagram";
import { supabaseServer } from "@/lib/supabase/server";

/** "Stop messages" for one interest record. Row-level security only lets people change their own. */
export async function stopInterest(form: FormData) {
  const id = String(form.get("id") ?? "");
  if (!id || !(await currentUser())) return;
  await (await supabaseServer()).from("interest").update({ opted_out_at: new Date().toISOString() }).eq("id", id);
  revalidatePath("/account");
}

/** 10 digits starting 6-9 (a leading +91, 91 or 0 and spaces are fine) → "+91…"; "" for empty; null when it is not a mobile number. */
function mobile(raw: FormDataEntryValue | null): string | null {
  let d = String(raw ?? "").replace(/\D/g, "");
  if (!d) return "";
  if (d.length === 12 && d.startsWith("91")) d = d.slice(2);
  if (d.length === 11 && d.startsWith("0")) d = d.slice(1);
  return /^[6-9]\d{9}$/.test(d) ? `+91${d}` : null;
}

function back(code: string, ok = false): never {
  revalidatePath("/account");
  redirect(`/account?${ok ? "ok" : "err"}=${code}#${code.startsWith("host") ? "host" : "details"}`);
}

/** Your details: name and booking number (the number filled in on the booking form; empty removes it). */
export async function saveMyDetails(form: FormData) {
  const me = await currentUser();
  if (!me) redirect("/signin?next=/account");
  const name = String(form.get("name") ?? "").trim().replace(/\s+/g, " ");
  if (name.length < 2 || name.length > 60) back("name");
  const phone = mobile(form.get("phone"));
  if (phone === null) back("phone");
  const { error } = await (await supabaseServer()).from("profiles").update({ full_name: name, contact_phone: phone || null }).eq("id", me.id);
  if (error) back("save");
  back("details", true);
}

/** Your host page: about, Instagram and the contact phone. The phone is required: it can be changed, not removed.
 *  The host name and city stay as they are (write to us to change them). */
export async function saveHostProfile(form: FormData) {
  const me = await currentUser();
  if (!me) redirect("/signin?next=/account");
  if (!me.host) redirect("/host/apply");
  const phone = mobile(form.get("phone"));
  if (!phone) back("host_phone");
  const instagram = instagramHandle(String(form.get("instagram") ?? ""));
  if (instagram === null) back("host_instagram");
  const about = String(form.get("about") ?? "").trim();
  if (about.length > 1000) back("host_about");
  const supabase = await supabaseServer();
  const { data: host } = await supabase.from("hosts").select("id").eq("profile_id", me.id).single();
  if (!host) back("host_save");
  const { error } = await supabase.from("hosts").update({ about, instagram: instagram || null }).eq("id", host.id);
  if (error) back("host_save");
  // change the saved phone, or add it if this host never gave one
  const { data: changed, error: phoneError } = await supabase.from("host_contacts").update({ phone }).eq("host_id", host.id).select("host_id");
  if (phoneError) back("host_save");
  if (!changed?.length) {
    const { error: addError } = await supabase.from("host_contacts").insert({ host_id: host.id, phone });
    if (addError) back("host_save");
  }
  revalidatePath("/host");
  back("host", true);
}
