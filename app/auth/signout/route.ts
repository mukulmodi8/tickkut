// "Sign out" posts here. POST only, so a link on another site cannot sign people out.
import { NextResponse, type NextRequest } from "next/server";
import { supabaseConfigured } from "@/lib/data";
import { supabaseServer } from "@/lib/supabase/server";

export async function POST(_request: NextRequest) {
  if (supabaseConfigured()) await (await supabaseServer()).auth.signOut();
  // a relative "/" keeps people on the address they used (LAN IP on a phone, or tickkut.com)
  return new NextResponse(null, { status: 303, headers: { Location: "/" } });
}
