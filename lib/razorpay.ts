// Razorpay, server side only. The keys come from .env.local / Vercel (RAZORPAY_KEY_ID, RAZORPAY_KEY_SECRET),
// never NEXT_PUBLIC_, so the secret never reaches a browser.
import "server-only"; // build error if a browser component ever imports this
import { createHmac } from "node:crypto";

export class RazorpayApiError extends Error {
  constructor(readonly status: number, message: string) {
    super(message);
    this.name = "RazorpayApiError";
  }
}

export function razorpayKeys() {
  const id = process.env.RAZORPAY_KEY_ID?.trim(), secret = process.env.RAZORPAY_KEY_SECRET?.trim();
  return id && secret ? { id, secret } : null;
}

/** Creates an order for the booking's total (paise). Razorpay's payment window can only take this exact amount. */
export async function createOrder(keys: { id: string; secret: string }, amountPaise: number, bookingId: string): Promise<string> {
  if (!Number.isSafeInteger(amountPaise) || amountPaise < 100) {
    throw new RangeError("Razorpay order amount must be at least 100 paise.");
  }

  const res = await fetch("https://api.razorpay.com/v1/orders", {
    method: "POST",
    headers: {
      Authorization: `Basic ${Buffer.from(`${keys.id}:${keys.secret}`).toString("base64")}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({ amount: amountPaise, currency: "INR", receipt: bookingId, notes: { booking_id: bookingId } }),
    cache: "no-store",
  });
  if (!res.ok) throw new RazorpayApiError(res.status, `Razorpay order failed (${res.status}): ${(await res.text()).slice(0, 300)}`);
  const order = (await res.json()) as { id?: string };
  if (!order.id) throw new Error("Razorpay order had no id");
  return order.id;
}

/** Proves to the database that this server made the order for this booking and amount (checked by attach_order). */
export function orderToken(secret: string, bookingId: string, orderId: string, amountPaise: number) {
  return createHmac("sha256", secret).update(`order:${bookingId}:${orderId}:${amountPaise}`).digest("hex");
}
