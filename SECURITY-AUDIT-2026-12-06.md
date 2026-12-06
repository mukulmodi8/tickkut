# Tickkut security audit (2026-12-06)

Audited: `projects/tickkut-app` (Next.js 16.5 + Supabase + Razorpay test mode), all 30 categories from the
"Vibe Coding Security Audit" checklist. This covers phases 1-3 only: the architecture, the findings and a fix plan.
**No code was changed.**

How it was checked: I read every migration, server action, route, auth helper and the payment code. I ran a secret
scan over the git history (nothing found, and only `.env.example` was ever committed) and `npm audit --omit=dev`
(0 vulnerabilities). The live Supabase, Razorpay and Vercel settings could not be seen from here, so they are marked
**Unverified**.

## 1. Architecture and trust boundaries

```
Browser ──(anon key + session cookie)──► Supabase Auth / PostgREST ──► Postgres (RLS + SECURITY DEFINER functions)
   │                                                                      ▲  Vault: razorpay_key_secret
   └──► Next.js server (server actions, /auth/callback, guests.csv) ──────┘  (signed in as the visitor, no service_role)
            │
            └──► api.razorpay.com (create order, key secret from server env)
Browser ──► checkout.razorpay.com (pay) ──► signature back ──► confirm_payment() checks HMAC in Postgres
```

- The database is the real security boundary. Anyone can call PostgREST directly with the public anon key, so every
  rule has to live in RLS or in a function, not in the Next.js code. Most rules already do.
- No `service_role` key is used anywhere. That's good, because a website bug can't turn into full database access.

## 2. Findings

| # | Vulnerability | Severity | Where | Status |
|---|---|---|---|---|
| F1 | SMS / email code abuse (SMS pumping, email bombing) | **High** | Supabase Auth config; `components/auth/SignInForm.tsx:121-127`, `AddPhone.tsx:241` | Unverified (config) |
| F2 | Paid but not booked when the browser closes (no webhook) | **High** (before live money) | `lib/actions/payment.ts`, `20261208000000_payments.sql` | Pending (known to-do) |
| F3 | Hosts can read guest data straight from `bookings`, skipping the 14-day window | Medium | `20261204000000_init.sql:708-709` | Pending |
| F4 | Race condition beats the per-person ticket limit | Medium | `20261207000000_audit_fixes.sql` (`start_booking`) | Pending |
| F5 | Seat blocking: `place_hold()` callable directly, no cap on holds | Medium | `20261204000000_init.sql:762` | Pending |
| F6 | Invite codes can be guessed (no attempt limit, 4 characters minimum) | Medium | `init.sql:413-417`, `host_tools.sql:127` | Pending |
| F7 | No security headers (CSP, clickjacking, Referrer-Policy) | Medium | `next.config.ts` | Pending |
| F8 | A verified host can rename itself and keep the verified badge | Low | `init.sql:646-653` | Pending |
| F9 | Enquiry form: one person can block it for everyone | Low | `20261205020000_enquiries.sql` (`submit_enquiry`) | Pending |
| F10 | `hosts.profile_id` (account id) readable by everyone | Low | `init.sql:649` | Pending |
| F11 | Tables added after init get Supabase's broad default grants | Low | `20261205020000_enquiries.sql` | Unverified (live DB) |
| F12 | Login callback builds the redirect address from request headers | Low | `app/auth/callback/route.ts:11-14` | Pending |
| F13 | Consent text for "I'm interested" is sent by the client | Low | `init.sql:477-495` / `audit_fixes.sql` | Pending |

### F1. SMS / email code abuse (High, Unverified)
- **Description:** The "+91 and 10 digits" check runs only in the browser. Anyone can call Supabase Auth directly with
  the public anon key and ask it to send codes to any phone number in the world, or to any email address.
- **Impact:** SMS pumping (toll fraud) can run up a large SMS bill quickly. Sign-in codes can also be sprayed at
  strangers, which hurts sender reputation once the Resend SMTP is on.
- **Fix:** Turn on CAPTCHA in Supabase (Auth → Attack Protection → Cloudflare Turnstile, which is free) and send the
  token from `signInWithOtp` / `updateUser`. Allow India only in the SMS provider's geo settings. Check Auth → Rate
  Limits (SMS and email per hour) and keep OTP expiry at 10 minutes or less.

### F2. Payment confirmed only by the browser (High before going live)
- **Evidence:** A booking is confirmed only when `PayButton`'s `handler` calls `confirmPayment`.
- **Impact:** If the guest closes the tab, loses network or the phone kills the browser after paying, Razorpay keeps
  the money but the booking expires. The guest has paid and has no ticket.
- **Fix:** Add a Razorpay webhook (`payment.captured` / `order.paid`) → a route that checks `X-Razorpay-Signature`
  with a separate webhook secret → calls the same confirm logic. It must be safe to run twice (`confirm_payment` already
  is). Also add a small reconcile job (check pending orders with Razorpay's Orders API). Needs the Vercel URL.

### F3. Hosts can read guest details directly (Medium)
- **Evidence:** `bookings_read` allows `public.owns_event(event_id)`. A host can query
  `/rest/v1/bookings?event_id=eq.<id>&select=*` and get every guest's name, phone, email and answers, including
  cancelled and unpaid bookings, for up to 90 days. `host_guest_list()` is meant to limit this to confirmed guests and
  14 days (`host_list_days`).
- **Impact:** It breaks the privacy promise and the DPDP purpose limit.
- **Fix:** Remove `owns_event(event_id)` from `bookings_read`. The app never reads `bookings` directly (checked), so
  nothing breaks. Hosts keep using `host_guest_list()`.

### F4. Race condition beats the per-person ticket limit (Medium)
- **Evidence:** `start_booking` checks `over_limit` *before* `place_hold` locks the session row. Two requests sent at
  the same moment by one account both see "0 tickets so far" and both succeed. On a free event that gives 2× (or N×)
  the limit.
- **Fix:** At the top of `start_booking`, lock the session first
  (`perform 1 from sessions where id = p_session for update`), then run the limit check.

### F5. Seat blocking (Medium)
- **Evidence:** `place_hold()` is granted to `authenticated`, so it can be called without making a booking. Each
  account can also hold `max_per_booking` seats on every date at once, and email-code accounts cost nothing to make.
- **Impact:** A few scripted accounts can keep an event looking sold out by renewing 15-minute holds.
- **Fix:** Revoke `execute on place_hold` from `authenticated` (`start_booking` still calls it as the owner). Cap the
  number of live holds or unpaid checkouts per account (for example 3 dates at once). Turnstile from F1 makes mass
  accounts harder.

### F6. Invite codes can be guessed (Medium)
- **Evidence:** A wrong code raises `invite_code_wrong` with no counting or slowdown. A 4-character code has about
  1.7 million options, which a script can try within hours.
- **Fix:** Count wrong tries per account per event (for example 10 per hour, then `too_many_tries`). Raise the
  minimum to 6 characters.

### F7. No security headers (Medium)
- **Evidence:** `next.config.ts` has no `headers()` and there is no `vercel.json`. Supabase's `@supabase/ssr` session
  cookies can be read by JavaScript (that's how the library works), so any future XSS could steal a session, and a CSP
  is the main safety net.
- **Fix:** Add headers in `next.config.ts`: `Content-Security-Policy` (self + Supabase URL + `checkout.razorpay.com`
  / `api.razorpay.com` + `frame-src` Razorpay, `frame-ancestors 'none'`), `X-Content-Type-Options: nosniff`,
  `Referrer-Policy: strict-origin-when-cross-origin`, `Permissions-Policy` (camera only on the check-in page, for QR
  later). Vercel adds HSTS itself.

### F8 to F13 (Low)
- **F8:** `grant update (public_name, ...) on hosts` means an approved host can rename itself to anything ("Tickkut
  Official") and keep the verified tick. Fix: remove `public_name` from the update grant. Name changes go through an
  RPC that sets the status back to pending, or through the owner.
- **F9:** The cap of "300 enquiries per hour across the whole site" means one bot fills it and real people get
  `too_many`. Fix: drop the global cap. Add Turnstile, or a per-IP limit in the server action.
- **F10:** `grant select on hosts to anon` includes `profile_id`. Fix: column-level grant without `profile_id` for
  anon. The app's own lookup can use `my_host_id()`.
- **F11:** On Supabase, new tables get insert/update/delete/truncate for `anon` and `authenticated` by default. RLS
  blocks the rows on `enquiries`, but add `revoke all ... from anon, authenticated` after each new table. Run the check
  query below to see the live grants.
- **F12:** The callback builds the address from `x-forwarded-host` / `host`. On Vercel this is set by Vercel, so the
  risk is low. In production, use `SITE.url` (or `NEXT_PUBLIC_SITE_URL`) and keep the header trick for dev only.
- **F13:** `register_interest` stores whatever `p_consent_text` the caller sends. It only affects their own record,
  but for DPDP proof the database should store its own copy of the wording (by version).

## 3. Passed checks (with evidence)

| Category | Result |
|---|---|
| 1 Broken access control / 2 IDOR | Host RPCs check `my_host_id()` / `owns_event()`; guest RPCs filter `user_id = auth.uid()`; host pages also gate with `requireHost()`. (F3 is the one gap.) |
| 3 Exposed API keys / 13 Env exposure | Only `NEXT_PUBLIC_SUPABASE_URL` and the anon key are public. The Razorpay secret is server-only and in Vault. `.env*` is gitignored and the history scan was clean. |
| 4 Price manipulation / 5 Negative quantity | Prices, fee and total are worked out in `start_booking` from `tiers`. Quantities must be positive whole numbers, are capped by `max_per_booking` and are backed by `CHECK` constraints. |
| 6 Fake payment | `attach_order` binds order to booking and amount with a server HMAC. `confirm_payment` checks Razorpay's signature in Postgres, is safe to run twice, and late payments become `refund_due`. (F2 is reliability, not forgery.) |
| 8 Privilege escalation / 29 Mass assignment | Column-level grants: users can change only `full_name`. `is_owner`, `hosts.status` and booking money/status can't be written by clients. Host writes go only through `save_event`. |
| 11 XSS | No `dangerouslySetInnerHTML`, `innerHTML` or `eval`; React escapes output. `map_link` accepts only `https://`. CSV export guards against formula injection. |
| 14 SQL injection | All access goes through PostgREST parameters. No dynamic SQL (`EXECUTE`) in any function. |
| 15 JWT / 22 Sessions / 23 OAuth | Supabase Auth handles tokens. The server uses `getUser()` (checked with Supabase), not `getSession()`. Google sign-in uses PKCE via `@supabase/ssr`. `safeNext()` blocks open redirects. Sign-out is POST-only. |
| 17 RLS | RLS is on for every table, everything started from `revoke all`, and views are `security_invoker`. Link-only events are hidden from lists. |
| 18 Tokens | Event codes, entry codes and booking ids come from `gen_random_uuid()` (CSPRNG). `Math.random` is used only for host-slug suffixes and avatar colours. |
| 19 CSRF | Next.js server actions check the Origin header. Supabase cookies are `SameSite=Lax`. |
| 28 Dependencies | `npm audit --omit=dev`: 0 vulnerabilities. Versions are pinned exactly. |

**Not applicable right now:** 7 Coupons (none), 10 Prompt injection (no AI), 12 File upload (poster upload comes
later; it will need Storage bucket policies, file type and size checks and owner-only paths), 20 CORS (no custom API;
Supabase's API is protected by RLS), 21 SSRF (the server fetches only the fixed Razorpay URL), 24 Prototype pollution
(no deep merges of user objects), 25 ReDoS (short, bounded patterns), 26 WebSockets (Realtime is not used yet),
27 SSTI (React only, no server templates).

## 4. Fix plan (waiting for approval)

**A. One new migration `20261209000000_security_fixes.sql` + SQL checks in `tests/sql/98-security-check.sql`** (you
paste it into the Supabase SQL editor, as before):
1. F3: `bookings_read` drops the host clause.
2. F4: `start_booking` locks the session before the limit check.
3. F5: revoke `place_hold` from `authenticated`, and cap live unpaid checkouts per account.
4. F6: an `invite_attempts` table with wrong tries limited per account per event, and a minimum code length of 6
   (existing 4-5 character codes keep working).
5. F8: host renames go through an RPC that resets the status to pending.
6. F9: drop the 300-per-hour global cap (Turnstile replaces it).
7. F10: column grants on `hosts` without `profile_id` for anon.
8. F11: explicit revoke on `enquiries`.
9. F13: the consent wording stored in the database by version.

**B. App code**
1. F7: security headers in `next.config.ts`, checked in the preview (Razorpay window and Google sign-in still work).
2. F12: the callback uses `SITE.url` in production.
3. F1: a Turnstile widget on sign-in, add-phone and the enquiry form (needs a free Cloudflare Turnstile site key: your
   sign-up).

**C. Settings only you can change (I'll give click-by-click steps)**
1. Supabase Auth: CAPTCHA on, rate limits checked, OTP expiry 10 minutes or less, Redirect URLs limited to
   `https://tickkut.com/**` (remove the LAN and trycloudflare entries before launch).
2. SMS provider: India-only geo permissions.
3. Razorpay (with the Vercel URL): webhook + webhook secret. F2 is built then.

**D. Tests:** new SQL checks for each fix (direct `place_hold` refused, host can't read `bookings`, two parallel
bookings respect the limit, 11th wrong invite code refused), then `npm test`, `npm run typecheck` and the existing
`tests/sql` checks on the local Postgres. No tests against the live Supabase project.

### Live grant check (paste into the Supabase SQL editor; read-only)
```sql
select table_name, grantee, string_agg(privilege_type, ', ') as privileges
from information_schema.role_table_grants
where table_schema = 'public' and grantee in ('anon', 'authenticated')
group by 1, 2 order by 1, 2;
```
