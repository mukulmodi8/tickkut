"use server";
import { redirect } from "next/navigation";
import { currentUser } from "@/lib/auth";
import { instagramHandle } from "@/lib/instagram";
import { SITE } from "@/lib/site";
import { supabaseServer } from "@/lib/supabase/server";

export type ApplyState = { error?: string };

const COLORS: [string, string][] = [["#e11d48", "#f97316"], ["#7c3aed", "#db2777"], ["#0f766e", "#22c55e"], ["#1d4ed8", "#06b6d4"], ["#b45309", "#facc15"]];

function slugify(s: string) {
  return s.toLowerCase().normalize("NFKD").replace(/[^\w\s-]/g, "").trim().replace(/[\s_]+/g, "-").replace(/-+/g, "-").slice(0, 32).replace(/^-|-$/g, "");
}

/** Creates the host profile (status "pending" until the owner verifies it).
 *  SMS on: the phone must be verified. SMS off: the typed number is saved in host_contacts for the owner to check. */
export async function applyAsHost(_: ApplyState, form: FormData): Promise<ApplyState> {
  const me = await currentUser();
  if (!me) redirect("/signin?as=host");
  if (SITE.smsOn && !me.phoneVerified) return { error: "Please verify your mobile number first." };
  if (me.host) redirect("/host");
  const phone = String(form.get("phone") ?? "").replace(/\D/g, "").replace(/^91(?=\d{10}$)/, "");
  if (!SITE.smsOn && !/^[6-9]\d{9}$/.test(phone)) return { error: "Please enter your 10-digit mobile number." };
  const name = String(form.get("name") ?? "").trim().replace(/\s+/g, " ");
  const about = String(form.get("about") ?? "").trim().slice(0, 1000);
  const city = String(form.get("city") ?? "");
  if (name.length < 2 || name.length > 60) return { error: "Your host name should be 2 to 60 characters." };
  if (!(SITE.liveCities as readonly string[]).includes(city)) return { error: "Pick your city." };
  const instagram = instagramHandle(String(form.get("instagram") ?? ""));
  if (instagram === null) return { error: "That Instagram username does not look right. Type it like mitti.studio, or leave it empty." };
  if (form.get("agree") !== "on") return { error: "Please accept the host agreement to continue." };
  let base = slugify(name);
  if (base.length < 3) base = `host-${base || "tk"}`;
  const supabase = await supabaseServer();
  const colors = COLORS[Math.floor(Math.random() * COLORS.length)]!;
  for (let i = 0; i < 4; i++) {
    const slug = i === 0 ? base : `${base}-${Math.random().toString(36).slice(2, 6)}`;
    const { error } = await supabase.from("hosts").insert({ profile_id: me.id, slug, public_name: name, about, city, avatar_colors: colors, ...(instagram ? { instagram } : {}) });
    if (!error) {
      if (!SITE.smsOn) {
        const { data: host } = await supabase.from("hosts").select("id").eq("profile_id", me.id).single();
        const { error: phoneError } = host ? await supabase.from("host_contacts").insert({ host_id: host.id, phone: `+91${phone}` }) : { error: { message: "host row not found" } };
        // the profile is saved, but without the number we cannot call the host to verify them
        if (phoneError) {
          console.error("host_contacts:", phoneError.message);
          return { error: `Your host profile is saved, but we could not save your mobile number. Please write to us at ${SITE.contactEmail} with it so we can verify you.` };
        }
      }
      redirect("/host?welcome=1");
    }
    if (error.code !== "23505" || !/slug/.test(error.message)) return { error: "Could not save your host profile. Please try again." };
  }
  return { error: "That name is taken. Try adding your area, e.g. \"Mitti Studio Napier Town\"." };
}

/** Saves what has been typed so far, so the Tickkut team can call people who leave before finishing (host_signup_drafts).
 *  The database ignores it once the host profile exists, trims every field and keeps it at most 90 days. */
export async function saveHostDraft(fields: { name: string; phone: string; city: string; instagram: string; about: string }) {
  const me = await currentUser();
  if (!me || me.host) return;
  const p = Object.fromEntries((["name", "phone", "city", "instagram", "about"] as const).map((k) => [k, String(fields[k] ?? "").slice(0, 1000)]));
  const { error } = await (await supabaseServer()).rpc("save_host_draft", { p });
  if (error) console.error("save_host_draft:", error.message);
}
