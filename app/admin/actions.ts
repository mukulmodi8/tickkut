"use server";
import { revalidatePath } from "next/cache";
import { supabaseServer } from "@/lib/supabase/server";

/** Owner only (the database refuses everyone else): approve, pause, reject or reset a host. */
export async function setHostStatus(form: FormData) {
  const supabase = await supabaseServer();
  const { error } = await supabase.rpc("admin_set_host_status", {
    p_host: String(form.get("host") ?? ""), p_status: String(form.get("status") ?? ""),
  });
  if (error) console.error("admin_set_host_status:", error.message);
  revalidatePath("/admin");
  revalidatePath("/", "layout");
}
