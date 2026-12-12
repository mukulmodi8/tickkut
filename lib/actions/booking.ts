"use server";
import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { safeNext } from "@/lib/auth";
import { razorpayKeys } from "@/lib/razorpay";
import { SITE } from "@/lib/site";
import { supabaseServer } from "@/lib/supabase/server";

export type BookState = { error?: string };

const MESSAGES: Record<string, string> = {
  // phase_sold_out must come before sold_out: errors are matched by the first key they contain
  phase_closed: "The price just moved to the next phase. Please check the new price and try again.",
  phase_sold_out: "Not that many tickets are left at this price. Try fewer, or wait for the next phase.",
  sold_out: "Sorry, there are not enough spots left on this date. Try fewer tickets or another date.",
  answer_required: "Please answer the host's required questions and tick the box at the end.",
  answer_invalid: "One of your answers did not look right. Please check them and try again.",
  invite_code_wrong: "That invite code is not right. Check it with the host and type it again.",
  phone_required: "Please add your mobile number, so the host can reach you about the event.",
  phone_invalid: "That mobile number does not look right. Type your 10-digit number.",
  invite_code_missing: "This event needs an invite code. Ask the host for it and type it in the Invite code box.",
  not_on_guest_list: "This event is for the host's guest list only. Sign in with the phone number or email the host invited, or ask the host to add you.",
  approval_required: "This event needs the host's approval before you can book.",
  bad_quantity: "Please choose how many tickets you want.",
  over_limit: "You already have tickets for this date, and this would go over the most one person can book. Pick fewer tickets.",
  session_closed: "This date is no longer open for booking. Please pick another date.",
  not_open_yet: "Booking has not opened yet. The opening time is on the event page.",
  not_on_sale: "This event is not open for booking right now.",
  too_many_tries: "Too many wrong invite codes. Please check the code with the host and try again in an hour.",
  too_many_checkouts: "You have unpaid checkouts for 3 other dates. Pay for or cancel one of them in My bookings first.",
  paid_closed: "Paid tickets open for booking soon. You can book free tickets now.",
};

/** Collects the booking box (date, tickets, answers, invite code) and starts the booking.
 *  Free: confirmed at once. Paid: the seats are held and the guest goes to checkout. */
export async function startBooking(_prev: BookState, form: FormData): Promise<BookState> {
  const back = safeNext(String(form.get("back") ?? ""), "/");
  const supabase = await supabaseServer();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) redirect(`/signin?next=${encodeURIComponent(back)}`);

  let items: unknown;
  try { items = JSON.parse(String(form.get("items") ?? "[]")); } catch { return { error: MESSAGES.bad_quantity }; }

  // No Razorpay keys on the server (live mode not approved yet): only free tickets can be booked, so no seats are held
  // for a checkout that cannot be paid.
  if (!razorpayKeys()) {
    const ids = Array.isArray(items) ? items.map((i) => String((i as { tier_id?: unknown })?.tier_id ?? "")) : [];
    const { data: tiers, error: tierError } = await supabase.from("tiers").select("price_paise").in("id", ids);
    if (tierError) return { error: MESSAGES.bad_quantity };
    if (tiers.some((t) => t.price_paise > 0)) return { error: MESSAGES.paid_closed };
  }

  // Answers: fields are named gq-<id>; "Other" adds gq-<id>-other; rule ticks send "on"; tick-any boxes send one gq-<id> per tick.
  const answers: Record<string, string | boolean | string[]> = {};
  for (const [key, raw] of form.entries()) {
    if (!key.startsWith("gq-") || key.endsWith("-other") || typeof raw !== "string") continue;
    const id = key.slice(3);
    const kind = String(form.get(`kind-${id}`) ?? "");
    const value = raw === "Other" ? `Other: ${String(form.get(`${key}-other`) ?? "").trim()}` : raw.trim();
    if (kind === "agree") { answers[id] = raw === "on"; continue; }
    if (kind === "multi") { answers[id] = [...((answers[id] as string[] | undefined) ?? []), value]; continue; }
    answers[id] = value;
  }

  // mobile number for the host: needed when the account has no number yet (SMS sign-in is off at launch)
  const phone = String(form.get("phone") ?? "").trim();
  const beenBefore = String(form.get("been_before") ?? "");
  if (!phone) {
    const { data: p } = await supabase.from("profiles").select("phone, contact_phone").eq("id", user.id).maybeSingle();
    if (!p?.phone && !p?.contact_phone) return { error: MESSAGES.phone_required };
  }

  // invite code: checked (and counted) on its own first, because a failed booking undoes everything it wrote
  const session = String(form.get("session") ?? ""), invite = String(form.get("invite") ?? "").trim();
  if (invite) {
    const { data: check } = await supabase.rpc("check_invite", { p_session: session, p_code: invite });
    if (check === "wrong") return { error: MESSAGES.invite_code_wrong };
    if (check === "too_many_tries") return { error: MESSAGES.too_many_tries };
  }

  const { data, error } = await supabase.rpc("start_booking", {
    p_session: session, p_items: items, p_answers: answers, p_invite: null, p_terms_version: SITE.termsVersion, p_phone: phone || null,
    p_been_before: beenBefore === "yes" ? true : beenBefore === "no" ? false : null,
  });
  if (error) {
    if (error.message.includes("invite_code_wrong") && !invite) return { error: MESSAGES.invite_code_missing };
    const code = Object.keys(MESSAGES).find((k) => error.message.includes(k));
    return { error: code ? MESSAGES[code] : "Something went wrong. Please try again." };
  }
  redirect(`/checkout/${data as string}`);
}

/** Leaves checkout: the unpaid booking is cancelled and its seats go back on sale. */
export async function cancelBooking(form: FormData) {
  const supabase = await supabaseServer();
  await supabase.rpc("cancel_booking", { p_booking: String(form.get("booking") ?? "") });
  redirect(safeNext(String(form.get("back") ?? ""), "/bookings"));
}

/** Gives back a free ticket before the date starts, so someone else can have the spots. */
export async function cancelFreeBooking(form: FormData) {
  const supabase = await supabaseServer();
  const { error } = await supabase.rpc("cancel_free_booking", { p_booking: String(form.get("booking") ?? "") });
  revalidatePath("/bookings");
  if (!error) redirect("/bookings?released=1");
}

const RATE_MESSAGES: Record<string, string> = {
  not_attended: "Only guests the host checked in at the door can rate.",
  too_early: "You can rate once the event has started.",
  rating_closed: `Ratings close ${SITE.ratingDays} days after the event.`,
  bad_stars: "Pick 1 to 5 stars.",
  bad_tags: "Pick up to 4 of the listed tags.",
  too_long: "Keep the review to 500 characters.",
};

export type RateState = { error?: string; saved?: boolean };

/** Saves the guest's stars, tags and short review for one booking (the database checks it is theirs and they attended). */
export async function rateBooking(_prev: RateState, form: FormData): Promise<RateState> {
  const stars = Number(form.get("stars"));
  if (!Number.isInteger(stars) || stars < 1 || stars > 5) return { error: RATE_MESSAGES.bad_stars };
  const { error } = await (await supabaseServer()).rpc("rate_booking", {
    p_booking: String(form.get("booking") ?? ""), p_stars: stars,
    p_tags: form.getAll("tags").map(String).slice(0, 4), p_review: String(form.get("review") ?? "").slice(0, 500),
  });
  if (error) {
    const code = Object.keys(RATE_MESSAGES).find((k) => error.message.includes(k));
    return { error: code ? RATE_MESSAGES[code] : "Could not save your rating. Please try again." };
  }
  revalidatePath("/bookings");
  return { saved: true };
}
