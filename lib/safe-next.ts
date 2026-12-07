/** Only allow going back to a page on this site after sign-in (never to another website).
 *  Tabs, line breaks and backslashes are refused too: browsers drop or flip them, so "/<tab>/evil.com" would become "//evil.com".
 *  No imports, so tests/safe-next.test.mjs can load it directly. */
export function safeNext(next: string | undefined, fallback = "/") {
  return next && next.startsWith("/") && !next.startsWith("//") && !/[\x00-\x1f\x7f\\]/.test(next) ? next : fallback;
}
