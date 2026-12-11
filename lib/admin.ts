// Owner page /admin: the tabs, a typed wrapper for the admin_* database functions, and plain-words messages.
// The database checks that the caller is the owner (profiles.is_owner) in every admin_* function; this file only reads.
import "server-only"; // build error if a browser component ever imports this
import { supabaseServer } from "@/lib/supabase/server";

export const ADMIN_TABS = [
  ["overview", "Overview"], ["hosts", "Hosts"], ["events", "Events"], ["bookings", "Bookings"], ["people", "People"],
  ["inbox", "Enquiries, reports & ratings"], ["categories", "Categories"], ["settings", "Settings"], ["emails", "Emails"], ["log", "Admin log"],
] as const;

export type AdminTab = (typeof ADMIN_TABS)[number][0];

export const isAdminTab = (t: unknown): t is AdminTab => ADMIN_TABS.some(([k]) => k === t);

/** Calls one admin_* function. Returns null (and logs) on error, so a broken tab never takes the whole page down. */
export async function adminGet<T>(fn: string, args?: Record<string, unknown>): Promise<T | null> {
  const { data, error } = await (await supabaseServer()).rpc(fn, args);
  if (error) {
    console.error(`${fn}:`, error.message);
    return null;
  }
  return data as T;
}

/** True when the signed-in person is an owner (the database decides). */
export async function isOwner() {
  return (await adminGet<boolean>("is_owner")) === true;
}

/** What the database's short error codes mean, in plain words. */
const ERRORS: Record<string, string> = {
  not_owner: "Only an owner can do that.",
  not_found: "That item was not found. It may have changed; reload the page.",
  confirm_required: "Tick “I'm sure” first (or type the words exactly).",
  bad_phone: "That is not a 10-digit Indian mobile number.",
  phone_required: "Hosts must keep a phone number. Type the new number to change it.",
  bad_name: "The name must be 2 to 60 characters (categories: 2 to 40).",
  bad_city: "Pick a city from the list.",
  bad_instagram: "Instagram usernames use only letters, numbers, dots and underscores (up to 30).",
  too_long: "That text is too long.",
  bad_title: "The title must be 3 to 90 characters.",
  bad_category: "Pick a category of the same type (workshop or event).",
  bad_place: "The area must be 2 to 60 characters, the venue up to 80.",
  bad_status: "That status is not allowed here.",
  has_bookings: "Guests hold tickets for this event, so it cannot be hidden. Cancel it instead (guests are emailed).",
  event_closed: "This event is already cancelled or over.",
  not_cancellable: "Only unpaid or confirmed bookings can be cancelled.",
  not_paid: "This booking was never paid, so there is nothing to refund.",
  bad_amount: "The refund must be more than ₹0 and not more than what the guest paid.",
  bad_kind: "Pick a valid type.",
  not_confirmed: "Ticket and reminder emails go only to confirmed bookings.",
  date_not_cancelled: "The “called off” email is only for dates that were called off.",
  no_email_address: "This booking has no usable email address.",
  last_owner: "You are the last owner. Add another owner first.",
  too_short: "Type at least 2 characters to search.",
  name_taken: "A category with that name already exists.",
  in_use: "Events use this category. Hide it instead (its kind cannot change either).",
  bad_input: "Some of the values are not valid.",
  unknown_setting: "Unknown setting.",
  "bad_setting:fee_order": "The fees must go: lowest fee ≤ fee floor ≤ fee maximum.",
  "bad_setting:email_from": "The “from” address must look like: Tickkut <hello@tickkut.com>",
  "bad_setting:site_url": "The site address must start with https:// and have no path, e.g. https://tickkut.com",
};

export function errorText(code: string) {
  if (ERRORS[code]) return ERRORS[code];
  if (code.startsWith("bad_setting:")) return `“${code.slice(12).replaceAll("_", " ")}” is outside its allowed range.`;
  return `That did not work (${code.slice(0, 60)}). Nothing was changed.`;
}

/** Success messages the actions can show, by code (codes only, so a link cannot put any text on the page). */
const DONE: Record<string, string> = {
  saved: "Saved.",
  host_status: "Host status changed.",
  date_cancelled: "Date called off. Guests with a ticket were emailed.",
  date_cancelled_refunds: "Date called off. Guests were emailed. Paid bookings are now “refund due”: refund them in Razorpay, then mark them refunded.",
  event_hidden: "Event hidden (back to draft). The host can still publish it again; pause the host to stop that.",
  event_cancelled: "Event cancelled. Guests with a ticket were emailed.",
  event_cancelled_refunds: "Event cancelled. Guests were emailed. Paid bookings are now “refund due”.",
  booking_cancelled: "Booking cancelled. No email was sent: tell the guest yourself.",
  refunded: "Refund recorded.",
  phone_saved: "Phone number saved.",
  phone_removed: "Phone number removed.",
  email_sent: "Email queued again. It goes out within a few minutes.",
  email_retry: "Email will be tried again.",
  owner_added: "They are now an owner.",
  owner_removed: "They are no longer an owner.",
  enquiry: "Enquiry updated.",
  report: "Report updated.",
  rating_hidden: "Rating hidden. It no longer shows or counts in the host's score.",
  rating_shown: "Rating shows again.",
  category_deleted: "Category deleted.",
  settings: "Settings saved. Remember to change lib/site.ts too, so the policy pages show the same numbers.",
  sample_removed: "Sample data removed.",
  removed: "Removed from the list.",
};

export const doneText = (code: string) => DONE[code] ?? null;

const TZ = "Asia/Kolkata";

export const when = (iso: string | null | undefined) =>
  iso ? new Date(iso).toLocaleString("en-IN", { timeZone: TZ, day: "numeric", month: "short", year: "2-digit", hour: "numeric", minute: "2-digit" }) : "—";

export const money = (paise: number | null | undefined) =>
  "₹" + ((paise ?? 0) / 100).toLocaleString("en-IN", { maximumFractionDigits: 2 });
