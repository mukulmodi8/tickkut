"use server";
import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { supabaseServer } from "@/lib/supabase/server";

export type SaveState = { error?: string; saved?: boolean };

const MESSAGES: Record<string, string> = {
  not_a_host: "Only hosts can add events. Create your host profile first.",
  host_paused: "Hosting is paused for your account. Write to us if you think this is a mistake.",
  not_found: "We could not find that event. It may have been removed.",
  event_closed: "This event has ended or was cancelled, so it cannot be changed.",
  approval_later: "\"Approval needed\" events are coming soon. Pick Public or Link only for now.",
  bad_title: "The event name should be 3 to 90 characters.",
  too_long: "The short line can be up to 140 characters and the description up to 4,000.",
  bad_category: "Pick a category.",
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
  ticket_has_bookings: "A ticket type you removed has already been booked, so it has to stay.",
  needs_date: "Add at least one future date before putting the event on sale.",
  needs_ticket: "Add at least one ticket type before putting the event on sale.",
  has_bookings: "People have booked this event, so it cannot go back to draft. Call off dates instead.",
  new_host_limit: "New hosts can have 2 events on sale at a time. We lift this once we have verified you.",
  bad_status: "Pick Save draft, Coming soon or Put on sale.",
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
  const { data, error } = await supabase.rpc("save_event", { p_event: id, p });
  if (error) return { error: message(error) };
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
