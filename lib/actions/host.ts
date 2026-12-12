"use server";
import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { supabaseServer } from "@/lib/supabase/server";

export type SaveState = { error?: string; saved?: boolean };

const MESSAGES: Record<string, string> = {
  not_a_host: "Only hosts can add events. Create your host profile first.",
  host_paused: "Hosting is paused for your account. Write to us if you think this is a mistake.",
  host_phone_required: "Add your mobile number on your account page first (Account → Your host details). Until then you can save this event as a draft.",
  not_found: "We could not find that event. It may have been removed.",
  event_closed: "This event has ended or was cancelled, so it cannot be changed.",
  approval_later: "\"Approval needed\" events are coming soon. Pick Public or Link only for now.",
  bad_title: "The event name should be 3 to 90 characters.",
  too_long: "The short line can be up to 140 characters and the description up to 4,000.",
  bad_category: "Pick a category.",
  kind_locked: "Workshop or local event cannot be changed once the event is live. Write to us if it needs changing.",
  bad_place: "Add the area (for example Napier Town).",
  bad_duration: "The event should last between 15 minutes and 24 hours.",
  bad_max: "Tickets per booking should be between 1 and 20.",
  too_many_points: "Keep \"What you'll do\" and \"What's included\" to 8 points each.",
  bad_questions: "One of your guest questions is not allowed. We never ask for ID numbers, bank details, passwords, religion, caste or health.",
  needs_announce: "Add a short note for coming-soon events, for example \"in January\".",
  bad_invite_code: "The invite code should be 6 to 20 letters or numbers, no spaces.",
  too_many_rows: "That is more dates or ticket types than we allow (30 dates, 10 ticket types).",
  bad_capacity: "Each date needs between 1 and 5,000 spots.",
  date_in_past: "One of the new dates is in the past. Pick a future date and time.",
  capacity_below_sold: "A date has more tickets sold than the spots you entered. Spots cannot go below tickets sold.",
  date_has_bookings: "A date you removed already has bookings. Use \"Call off this date\" instead.",
  bad_ticket: "Each ticket type needs a name and a price between ₹0 and ₹1,00,000.",
  phase_count: "Selling in phases needs 2 to 5 phases.",
  bad_phase_qty: "Each phase needs a number of tickets between 1 and 5,000.",
  bad_phase_time: "Each phase must end after the one before it. Check the end times.",
  last_phase: "The last phase is already on sale.",
  bad_poster: "That poster could not be saved. Please pick the picture again.",
  not_a_draft: "Only drafts can be deleted. Set the event to Draft and save first.",
  draft_has_bookings: "This event has had bookings, so it cannot be deleted. You can call off its dates instead.",
  no_phase_on_sale: "No phase is on sale right now (they are all sold out).",
  no_live_date: "There is no upcoming date taking bookings.",
  bad_booking_open: "Booking has to open before the event starts. Check the two dates.",
  phase_before_open: "One of your phases ends before booking opens. Change the phase's end or the opening time.",
  not_phased: "Save the event with \"Price in phases\" first.",
  ticket_has_bookings: "A ticket type you removed has already been booked, so it has to stay.",
  needs_date: "Add at least one future date before putting the event on sale.",
  needs_ticket: "Add at least one ticket type before putting the event on sale.",
  has_bookings: "People have booked this event, so it cannot go back to draft. Call off dates instead.",
  new_host_limit: "New hosts can have 2 events on sale at a time. We lift this once we have verified you.",
  bad_status: "Pick Save draft, Coming soon or Put on sale.",
  guest_list_link_only: "A guest list works only for Link only events. Pick Link only and save first.",
  guest_list_empty: "Add at least one phone number or email before turning the guest list on.",
  too_many_guests: "A guest list can have up to 500 people.",
  paid_tickets: "This date has paid tickets. Calling it off needs refunds, which open with online payments. Write to us for now.",
};

function message(err: { message: string }) {
  const code = Object.keys(MESSAGES).find((k) => err.message.includes(k));
  return code ? MESSAGES[code]! : "Something went wrong. Please try again.";
}

/** Saves the event editor. The editor sends everything as one JSON field ("event"). */
export async function saveEvent(_prev: SaveState, form: FormData): Promise<SaveState> {
  let p: Record<string, unknown>;
  try { p = JSON.parse(String(form.get("event") ?? "{}")); } catch { return { error: "Something went wrong. Please try again." }; }
  const id = typeof p.id === "string" && /^[0-9a-f-]{36}$/i.test(p.id) ? p.id : null;
  // new invite codes: at least 6 characters (shorter ones are too easy to guess)
  if (typeof p.invite_code === "string" && p.invite_code !== "" && p.invite_code.length < 6) return { error: MESSAGES.bad_invite_code };
  const supabase = await supabaseServer();
  const { data, error } = await supabase.rpc("save_event_form", { p_event: id, p });
  if (error) return { error: message(error) };
  // how long online booking stays open after a date starts is saved on its own (set_late_booking, 20270101000000), when it changed
  const late = [0, 15, 30, 60].includes(Number(p.late_booking_min)) ? Number(p.late_booking_min) : 0;
  if (late !== Number(p.late_booking_was ?? 0)) {
    const { error: lateErr } = await supabase.rpc("set_late_booking", { p_event: id ?? (data as string), p_min: late });
    if (lateErr && id) return { error: message(lateErr) };
  }
  revalidatePath("/host");
  if (!id) redirect(`/host/events/${data as string}?saved=1`);
  revalidatePath(`/host/events/${id}`);
  return { saved: true };
}

/** Calls off one date of an event (eventId is bound by the editor; the database checks the event is yours). */
export async function cancelDate(eventId: string, _prev: SaveState, form: FormData): Promise<SaveState> {
  const supabase = await supabaseServer();
  const { error } = await supabase.rpc("cancel_date", { p_session: String(form.get("session") ?? "") });
  if (error) return { error: message(error) };
  revalidatePath(`/host/events/${eventId}`);
  revalidatePath("/host");
  return { saved: true };
}

export type NextPhaseState = SaveState & { phase?: string };

/** Ends the phase on sale now and opens the next one (20270106000000_next_phase_and_preview.sql). */
export async function nextPhase(eventId: string, _prev: NextPhaseState): Promise<NextPhaseState> {
  const supabase = await supabaseServer();
  const { data, error } = await supabase.rpc("next_phase", { p_event: eventId });
  if (error) return { error: message(error) };
  revalidatePath(`/host/events/${eventId}`);
  return { saved: true, phase: data as string };
}

/** Saves (or with null removes) the event's uploaded poster, then deletes the old file (20270107000000_event_posters.sql). */
export async function setPoster(eventId: string, path: string | null): Promise<SaveState> {
  const supabase = await supabaseServer();
  const { data: old, error } = await supabase.rpc("set_poster", { p_event: eventId, p_path: path });
  if (error) return { error: message(error) };
  if (old && old !== path) await supabase.storage.from("posters").remove([old as string]); // a leftover file is harmless
  // no revalidatePath: it would reload the editor and drop the host's unsaved changes; the editor updates itself
  return { saved: true };
}

/** Deletes a draft that never had a booking (20270108000000_delete_draft.sql) and its poster file, then goes to the dashboard. */
export async function deleteDraft(eventId: string, _prev: SaveState): Promise<SaveState> {
  const supabase = await supabaseServer();
  const { data: poster, error } = await supabase.rpc("delete_draft", { p_event: eventId });
  if (error) return { error: message(error) };
  if (poster) await supabase.storage.from("posters").remove([poster as string]);
  revalidatePath("/host");
  redirect("/host");
}

export type GuestListState = SaveState & { count?: number };

/** Saves the guest list of a link-only event: one phone number or email per line. */
export async function saveGuestList(eventId: string, _prev: GuestListState, form: FormData): Promise<GuestListState> {
  const on = form.get("on") === "on";
  const entries = String(form.get("entries") ?? "").split(/[\n,;]+/).map((s) => s.trim()).filter(Boolean);
  const supabase = await supabaseServer();
  const { data, error } = await supabase.rpc("set_guest_list", { p_event: eventId, p_on: on, p_entries: entries });
  if (error) {
    const bad = /bad_guest_entry: (.*)/.exec(error.message)?.[1];
    if (bad) return { error: `"${bad}" is not a 10-digit phone number or an email. Fix or remove that line.` };
    return { error: message(error) };
  }
  revalidatePath(`/host/events/${eventId}`);
  return { saved: true, count: data as number };
}

export type CheckInResult = {
  result: "ok" | "already" | "not_found" | "date_cancelled" | "wrong_day" | "error";
  code?: string; name?: string; qty?: number; checked_in?: number; checked_in_at?: string; starts_at?: string;
};

export async function checkIn(eventId: string, code: string, people?: number): Promise<CheckInResult> {
  const supabase = await supabaseServer();
  const { data, error } = await supabase.rpc("check_in", { p_event: eventId, p_code: code, p_people: people ?? null });
  if (error || !data) return { result: "error" };
  return data as CheckInResult;
}

export async function undoCheckIn(bookingId: string): Promise<boolean> {
  const supabase = await supabaseServer();
  const { error } = await supabase.rpc("undo_check_in", { p_booking: bookingId });
  return !error;
}

/** The host's public reply under a guest's rating (empty removes it). */
export async function replyRating(_prev: SaveState, form: FormData): Promise<SaveState> {
  const { error } = await (await supabaseServer()).rpc("host_reply_rating", { p_rating: String(form.get("rating") ?? ""), p_reply: String(form.get("reply") ?? "") });
  if (error) return { error: error.message.includes("too_long") ? "Keep your reply to 500 characters." : "Could not save your reply. Please try again." };
  revalidatePath("/host/ratings");
  return { saved: true };
}

/** Asks Tickkut to look at a rating (abuse, fake, personal details). Only Tickkut can hide it. */
export async function reportRating(form: FormData) {
  await (await supabaseServer()).rpc("host_report_rating", { p_rating: String(form.get("rating") ?? "") });
  revalidatePath("/host/ratings");
}
