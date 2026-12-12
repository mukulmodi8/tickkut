// Razorpay calls this address after every captured payment, so a guest who never came back to the site still gets the ticket.
// The message goes to the database untouched; razorpay_webhook() checks Razorpay's signature there (secret in Supabase Vault).
import { createClient } from "@supabase/supabase-js";
import { SUPABASE_KEY, SUPABASE_URL, supabaseConfigured } from "@/lib/supabase/env";

export async function POST(req: Request) {
  const signature = req.headers.get("x-razorpay-signature");
  if (!signature) return Response.json({ error: "bad_signature" }, { status: 400 });
  if (!supabaseConfigured()) return Response.json({ error: "not_set_up" }, { status: 503 });
  const body = await req.text();
  const supabase = createClient(SUPABASE_URL, SUPABASE_KEY, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data, error } = await supabase.rpc("razorpay_webhook", { p_body: body, p_signature: signature });
  if (!error) return Response.json({ result: data });
  console.error("razorpay_webhook:", error.message);
  if (error.message.includes("bad_signature")) return Response.json({ error: "bad_signature" }, { status: 400 });
  return Response.json({ error: "try_again" }, { status: 500 });   // not 2xx: Razorpay sends the message again later
}
