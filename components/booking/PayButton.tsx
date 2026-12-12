"use client";
import { useRouter } from "next/navigation";
import { useState } from "react";
import { confirmPayment, startPayment } from "@/lib/actions/payment";

type RazorpayResponse = { razorpay_payment_id: string; razorpay_order_id: string; razorpay_signature: string };
type RazorpayFailure = { error?: { description?: string } };
type RazorpayWindow = { open(): void; on(event: string, cb: (response?: RazorpayFailure) => void): void };
declare global { interface Window { Razorpay?: new (options: Record<string, unknown>) => RazorpayWindow } }

/** Razorpay's own payment window (UPI, cards, netbanking), loaded only when the guest taps Pay. */
function loadCheckout(): Promise<boolean> {
  if (window.Razorpay) return Promise.resolve(true);
  return new Promise((done) => {
    const s = document.createElement("script");
    s.src = "https://checkout.razorpay.com/v1/checkout.js";
    s.onload = () => done(true);
    s.onerror = () => done(false);
    document.body.appendChild(s);
  });
}

export default function PayButton({ bookingId, label }: { bookingId: string; label: string }) {
  const router = useRouter();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  async function pay() {
    setBusy(true);
    setError("");
    try {
      const [loaded, start] = await Promise.all([loadCheckout(), startPayment(bookingId)]);
      if (!start.ok) { setError(start.error); setBusy(false); return; }
      if (!loaded || !window.Razorpay) { setError("Could not open the payment window. Check your internet and try again."); setBusy(false); return; }
      const rzp = new window.Razorpay({
        key: start.key, order_id: start.orderId, amount: start.amount, currency: "INR",
        name: "Tickkut", description: start.description,
        prefill: { name: start.name, email: start.email, contact: start.contact },
        theme: { color: "#e11d48" },
        timeout: start.timeoutSec,
        modal: { confirm_close: true, ondismiss: () => setBusy(false) },
        handler: async (r: RazorpayResponse) => {
          try {
            const res = await confirmPayment(bookingId, r.razorpay_order_id, r.razorpay_payment_id, r.razorpay_signature);
            if (res.state === "confirmed") { router.push(`/bookings?new=${bookingId}`); return; }
            setError(res.message ?? "We could not confirm your payment. Please contact support if money was taken.");
            router.refresh();
          } catch {
            setError("We could not confirm your payment. If money was taken, contact support with your booking details.");
          } finally {
            setBusy(false);
          }
        },
      });
      rzp.on("payment.failed", (response) => {
        const description = response?.error?.description?.trim();
        setError(description
          ? `Payment failed: ${description}. If your bank shows a debit, check with your bank before retrying.`
          : "That payment did not go through. If your bank shows a debit, check with your bank before retrying.");
      });
      rzp.open();
    } catch {
      setError("Could not start checkout. Please try again in a moment.");
      setBusy(false);
    }
  }

  return (
    <>
      <button type="button" className="btn block" onClick={pay} disabled={busy}>{busy ? "Opening payment…" : label}</button>
      {error && <p className="book-error" role="alert">{error}</p>}
    </>
  );
}
