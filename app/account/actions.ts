"use server";
import { revalidatePath } from "next/cache";
import { currentUser } from "@/lib/auth";
import { supabaseServer } from "@/lib/supabase/server";

/** "Stop messages" for one interest record. Row-level security only lets people change their own. */
export async function stopInterest(form: FormData) {
  const id = String(form.get("id") ?? "");
  if (!id || !(await currentUser())) return;
  await (await supabaseServer()).from("interest").update({ opted_out_at: new Date().toISOString() }).eq("id", id);
  revalidatePath("/account");
}
