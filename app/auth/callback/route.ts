// Google sends people back here after they choose their account. We swap the one-time code for a session cookie.
import { NextResponse, type NextRequest } from "next/server";
import { safeNext } from "@/lib/auth";
import { SITE } from "@/lib/site";
import { supabaseConfigured } from "@/lib/data";
import { supabaseServer } from "@/lib/supabase/server";

export async function GET(request: NextRequest) {
  const { searchParams } = request.nextUrl;
  // Send people back to the address they actually used (a phone on the LAN IP, or tickkut.com),
  // not the dev server's own "localhost", which on a phone means the phone itself.
  const host = request.headers.get("x-forwarded-host") ?? request.headers.get("host");
  const proto = request.headers.get("x-forwarded-proto") ?? request.nextUrl.protocol.replace(":", "");
  // On the live site always go back to tickkut.com, never to an address taken from request headers.
  const origin = process.env.VERCEL_ENV === "production" ? SITE.url : host ? `${proto}://${host}` : request.nextUrl.origin;
  const code = searchParams.get("code");
  const next = safeNext(searchParams.get("next") ?? undefined);
  if (code && supabaseConfigured()) {
    const supabase = await supabaseServer();
    const { error } = await supabase.auth.exchangeCodeForSession(code);
    if (!error) return NextResponse.redirect(new URL(next, origin));
  }
  return NextResponse.redirect(new URL(`/signin?error=google&next=${encodeURIComponent(next)}`, origin));
}
