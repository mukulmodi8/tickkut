"use server";
// Owner page actions. Each one calls an admin_* database function, which refuses anyone who is not an owner,
// checks the values and writes the admin log. Afterwards the page reloads on the same tab with a message.
import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { isAdminTab } from "@/lib/admin";
import { supabaseServer } from "@/lib/supabase/server";

const str = (form: FormData, k: string) => String(form.get(k) ?? "");
const sure = (form: FormData) => form.get("sure") === "on";

/** Runs one admin function, then goes back to the tab (with the search kept) and shows a message. */
async function run(form: FormData, fn: string, args: Record<string, unknown>, ok: string | ((data: unknown) => string), needsSure = false): Promise<never> {
  const tab = isAdminTab(form.get("tab")) ? str(form, "tab") : "overview";
  const back = new URLSearchParams({ tab });
  for (const k of ["q", "f"]) if (form.get(k)) back.set(k, str(form, k).slice(0, 100));
  if (needsSure && !sure(form)) {
    back.set("err", "confirm_required");
    redirect(`/admin?${back}`);
  }
  const { data, error } = await (await supabaseServer()).rpc(fn, args);
  if (error) {
    console.error(`${fn}:`, error.message);
    back.set("err", error.message.slice(0, 80));
  } else {
    back.set("ok", typeof ok === "function" ? ok(data) : ok);
  }
  revalidatePath("/admin");
  revalidatePath("/", "layout"); // public pages show hosts, events and categories
  redirect(`/admin?${back}`);
}

// ---------- hosts ----------

export async function setHostStatus(form: FormData) {
  const status = str(form, "status");
  await run(form, "admin_set_host_status", { p_host: str(form, "host"), p_status: status }, "host_status", status !== "approved");
}

export async function updateHost(form: FormData) {
  await run(form, "admin_update_host", {
    p_host: str(form, "host"),
    p: { name: str(form, "name"), about: str(form, "about"), city: str(form, "city"), instagram: str(form, "instagram") },
  }, "saved");
}

/** A host's contact phone can be changed, never removed (the database refuses an empty one with phone_required). */
export async function setHostPhone(form: FormData) {
  await run(form, "admin_update_host", { p_host: str(form, "host"), p: { phone: str(form, "phone") } }, "phone_saved", false);
}

/** After calling someone who left the host form: the reason they gave. */
export async function noteHostDraft(form: FormData) {
  await run(form, "admin_host_draft_note", { p_profile: str(form, "profile"), p_note: str(form, "note") }, "saved");
}

export async function removeHostDraft(form: FormData) {
  await run(form, "admin_host_draft_remove", { p_profile: str(form, "profile") }, "removed", true);
}

// ---------- events ----------

/** Workshop or local event: hosts cannot change it once the event is live, owners can (with a category of the new type). */
export async function changeEventType(form: FormData) {
  await run(form, "admin_change_event_type", { p_event: str(form, "event"), p_category: str(form, "category") }, "saved", true);
}

export async function updateEvent(form: FormData) {
  await run(form, "admin_update_event", {
    p_event: str(form, "event"),
    p: { title: str(form, "title"), tagline: str(form, "tagline"), about: str(form, "about"), category: str(form, "category"),
      area: str(form, "area"), venue_name: str(form, "venue_name") },
  }, "saved");
}

export async function cancelDate(form: FormData) {
  await run(form, "admin_cancel_date", { p_session: str(form, "session") },
    (n) => (Number(n) > 0 ? "date_cancelled_refunds" : "date_cancelled"), true);
}

export async function setEventStatus(form: FormData) {
  const status = str(form, "status");
  await run(form, "admin_set_event_status", { p_event: str(form, "event"), p_status: status },
    (n) => (status === "draft" ? "event_hidden" : Number(n) > 0 ? "event_cancelled_refunds" : "event_cancelled"), true);
}

// ---------- bookings ----------

export async function cancelBooking(form: FormData) {
  await run(form, "admin_cancel_booking", { p_booking: str(form, "booking") }, "booking_cancelled", true);
}

export async function markRefunded(form: FormData) {
  const paise = Math.round(Number(str(form, "rupees").replace(/[^0-9.]/g, "")) * 100);
  await run(form, "admin_mark_refunded", { p_booking: str(form, "booking"), p_paise: Number.isFinite(paise) ? paise : 0 }, "refunded", true);
}

export async function setBookingPhone(form: FormData) {
  const phone = form.get("remove") ? "" : str(form, "phone");
  await run(form, "admin_set_booking_phone", { p_booking: str(form, "booking"), p_phone: phone }, phone ? "phone_saved" : "phone_removed", !phone);
}

export async function resendEmail(form: FormData) {
  await run(form, "admin_resend_email", { p_booking: str(form, "booking"), p_kind: str(form, "kind") }, "email_sent");
}

// ---------- emails ----------

export async function retryEmail(form: FormData) {
  await run(form, "admin_retry_email", { p_id: Number(str(form, "id")) }, "email_retry");
}

// ---------- people ----------

export async function setOwner(form: FormData) {
  const on = str(form, "on") === "1";
  await run(form, "admin_set_owner", { p_user: str(form, "user"), p_on: on }, on ? "owner_added" : "owner_removed", true);
}

export async function setUserPhone(form: FormData) {
  const phone = form.get("remove") ? "" : str(form, "phone");
  await run(form, "admin_set_user_phone", { p_user: str(form, "user"), p_phone: phone }, phone ? "phone_saved" : "phone_removed", !phone);
}

// ---------- enquiries and reports ----------

export async function setEnquiry(form: FormData) {
  await run(form, "admin_set_enquiry", { p_id: str(form, "id"), p_handled: str(form, "handled") === "1" }, "enquiry");
}

export async function setRatingHidden(form: FormData) {
  const hidden = str(form, "hidden") === "1";
  await run(form, "admin_set_rating_hidden", { p_id: str(form, "id"), p_hidden: hidden }, hidden ? "rating_hidden" : "rating_shown");
}

export async function setReport(form: FormData) {
  await run(form, "admin_set_report", { p_id: str(form, "id"), p_status: str(form, "status"), p_note: str(form, "note") }, "report");
}

// ---------- categories ----------

export async function saveCategory(form: FormData) {
  await run(form, "admin_save_category", {
    p_old: str(form, "old") || null, p_name: str(form, "name"), p_kind: str(form, "kind"), p_icon: str(form, "icon"),
    p_sort: Number(str(form, "sort")) || 0, p_hidden: form.get("hidden") === "on",
  }, "saved");
}

export async function deleteCategory(form: FormData) {
  await run(form, "admin_delete_category", { p_name: str(form, "name") }, "category_deleted", true);
}

// ---------- settings ----------

const RUPEE_KEYS = ["fee_floor_paise", "fee_lowest_paise", "fee_max_paise", "fee_above_from_paise", "new_host_sales_limit_paise"];

export async function updateSettings(form: FormData) {
  const p: Record<string, string | number> = {};
  for (const [k, v] of form.entries()) {
    if (!k.startsWith("s_") || typeof v !== "string" || v.trim() === "") continue;
    const key = k.slice(2);
    if (key === "email_from" || key === "site_url") p[key] = v.trim();
    // rupee boxes are saved as paise; bad input is sent as is, so the database names the setting that is wrong
    else if (RUPEE_KEYS.includes(key)) p[key] = /^\d+(\.\d{1,2})?$/.test(v.trim()) ? Math.round(Number(v) * 100) : v.trim();
    else p[key] = v.trim();
  }
  await run(form, "admin_update_settings", { p }, "settings", true);
}

// ---------- sample data ----------

export async function removeSampleData(form: FormData) {
  await run(form, "admin_remove_sample_data", { p_confirm: str(form, "words").trim() }, "sample_removed", true);
}
