"use server";
import { revalidatePath } from "next/cache";
import { currentUser } from "@/lib/auth";
import { myBooking } from "@/lib/bookings";
import { createOrder, orderToken, razorpayKeys, RazorpayApiError } from "@/lib/razorpay";
import { supabaseServer } from "@/lib/supabase/server";

export type PayStart =
  | { ok: true; key: string; orderId: string; amount: number; description: string; name: string; email: string; contact: string; timeoutSec: number }
  | { ok: false; error: string };

const CLOSED = "This checkout is no longer open. Please book again.";

/** Gets the Razorpay order for an unpaid booking (made once, reused if the guest tries again). */
export async function startPayment(bookingId: string): Promise<PayStart> {
  const keys = razorpayKeys();
  if (!keys) return { ok: false, error: "Online payment is not switched on yet." };
  const me = await currentUser();
  if (!me) return { ok: false, error: "Please sign in again." };
  const b = await myBooking(bookingId);
  if (!b || b.state !== "awaiting_payment" || !b.holdExpiresAt) return { ok: false, error: CLOSED };
  // Razorpay's window closes itself a little before the seats are released
  const timeoutSec = Math.floor((new Date(b.holdExpiresAt).getTime() - Date.now()) / 1000) - 10;
  if (timeoutSec < 60) return { ok: false, error: "Your spots are about to be released. Please book again." };

  const supabase = await supabaseServer();
  let { data: orderId } = await supabase.rpc("booking_order", { p_booking: b.id }) as { data: string | null };
  if (!orderId) {
    try {
      orderId = await createOrder(keys, b.totalPaise, b.id);
    } catch (e) {
      console.error(e);
      if (e instanceof RazorpayApiError && (e.status === 401 || e.status === 403)) {
        return { ok: false, error: "Online payment is not available right now. Nothing was charged. Please try again later." };
      }
      if (e instanceof RazorpayApiError && e.status === 400) {
        return { ok: false, error: "Razorpay rejected this order. Please contact support and try again later." };
      }
      return { ok: false, error: "Could not reach the payment service. Please try again in a minute." };
    }
    const { error } = await supabase.rpc("attach_order", {
      p_booking: b.id, p_order: orderId, p_amount: b.totalPaise, p_token: orderToken(keys.secret, b.id, orderId, b.totalPaise),
    });
    if (error?.message.includes("order_exists")) {
      // a second tap got there first: use its order
      orderId = (await supabase.rpc("booking_order", { p_booking: b.id }) as { data: string | null }).data;
    } else if (error) {
      console.error("attach_order:", error.message);
      if (/payments_off|bad_token/.test(error.message)) return { ok: false, error: "Online payment is not set up correctly yet. Please try again later." };
      return { ok: false, error: CLOSED };
    }
    if (!orderId) return { ok: false, error: CLOSED };
  }
  return {
    ok: true, key: keys.id, orderId, amount: b.totalPaise, description: b.event.title,
    name: me.name, email: me.email ?? "", contact: me.phone ?? "", timeoutSec,
  };
}

export type PayResult = { state: "confirmed" | "refund_due" | "error"; message?: string };

/** Razorpay's window says the payment went through. The database checks Razorpay's signature before confirming. */
export async function confirmPayment(bookingId: string, orderId: string, paymentId: string, signature: string): Promise<PayResult> {
  if (!bookingId?.trim() || !orderId?.trim() || !paymentId?.trim() || !signature?.trim()) {
    return { state: "error", message: "Payment details are missing. Please try again or contact support." };
  }

  const supabase = await supabaseServer();
  const { data, error } = await supabase.rpc("confirm_payment", {
    p_booking: bookingId, p_order: orderId, p_payment: paymentId, p_signature: signature,
  });
  revalidatePath("/bookings");
  if (error) {
    console.error("confirm_payment:", error.message);
    return { state: "error", message: "We could not confirm your payment. If money was taken, it is safe: write to us with your booking and we will sort it out." };
  }
  return data === "confirmed"
    ? { state: "confirmed" }
    : { state: "refund_due", message: "Your payment came in after your spots were released and the date filled up, so we could not book you. You get a full refund." };
}
