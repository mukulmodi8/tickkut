// Runs before each page: refreshes the visitor's Supabase sign-in cookies so they stay signed in.
// Does nothing until the Supabase keys are set.
import { createServerClient } from "@supabase/ssr";
import { NextResponse, type NextRequest } from "next/server";
import { SUPABASE_KEY, SUPABASE_URL } from "@/lib/supabase/env";

export async function proxy(request: NextRequest) {
  const url = SUPABASE_URL, key = SUPABASE_KEY;
  let response = NextResponse.next({ request });
  if (!url || !key) return response;
  const supabase = createServerClient(url, key, {
    cookies: {
      getAll: () => request.cookies.getAll(),
      setAll(list, headers) {
        list.forEach(({ name, value }) => request.cookies.set(name, value));
        response = NextResponse.next({ request });
        list.forEach(({ name, value, options }) => response.cookies.set(name, value, options));
        Object.entries(headers ?? {}).forEach(([k, v]) => response.headers.set(k, v));
      },
    },
  });
  await supabase.auth.getClaims();   // checks the sign-in token locally and renews it with Supabase only when it has expired
  return response;
}

export const config = {
  // pages only: skip Next's files, images and icons
  matcher: ["/((?!_next/static|_next/image|icon.svg|apple-icon.png|favicon.ico|.*\.(?:svg|png|jpg|jpeg|webp|ico)$).*)"],
};
