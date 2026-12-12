# Switching on the database and sign-in (Supabase)

Only you can do these steps (they need your own accounts). They are free to start.
Do them in order. Each takes a few minutes. Never paste keys or passwords into a chat.

## 1. Create the project

1. Go to supabase.com and sign up (Continue with GitHub or email).
2. **New project**: name `tickkut`, region **Mumbai (ap-south-1)**.
3. It asks for a **database password**: let it generate one and save it in your password manager. You will rarely need it.

## 2. Create the tables

**New, empty project?** Paste all of `supabase/full-setup.generated.sql` into **SQL Editor → New query** and press **Run** once: it is steps 1–3 below in one file (rebuild it from the files below if they change).

Otherwise, in the project, open **SQL Editor → New query**, then for each file below: open it in this folder, copy everything, paste, press **Run**.

1. Every file in `supabase/migrations/`, one at a time, oldest first (the names start with the date, so go in name order):
   `20261204000000_init.sql` (all the tables and security rules), then `20261205000000_guest_questions_more.sql`,
   `20261205010000_bookings.sql`, `20261205020000_enquiries.sql`, `20261206000000_host_tools.sql`,
   `20261207000000_audit_fixes.sql` and `20261208000000_payments.sql`. Each should say "Success". Already set up? Run only the files you have not run yet.
2. Run `supabase/cron.sql` (switches on pg_cron and schedules the nightly clean-up of old personal data).
3. Optional, to try the site with the sample events: run `supabase/sample-data.sql`.
   Before launch run `supabase/remove-sample-data.sql` to take them out again.

## 3. Sign-in settings (Authentication menu)

**URL Configuration**
- Site URL: `http://localhost:5500` for now (change to `https://tickkut.com` at launch).
- Redirect URLs: add `http://localhost:5500/auth/callback` and `https://tickkut.com/auth/callback`.

**Email code** (on by default)
- **Emails → Templates → Magic Link**: make sure the email shows the code. Replace the body with, for example:
  `Your Tickkut code is {{ .Token }}. It expires in 1 hour. If you did not ask for it, ignore this email.`
- Supabase's built-in email only sends a few emails per hour (fine for testing). Before launch, set up your own sender under **Emails → SMTP** (e.g. Brevo or Resend, both have free plans).

**Continue with Google**
1. In Google Cloud Console (console.cloud.google.com): create a project, then **APIs & Services → OAuth consent screen** (External, app name Tickkut, your support email).
2. **Credentials → Create credentials → OAuth client ID → Web application**. Under "Authorized redirect URIs" add the callback URL Supabase shows you on its Google provider page (it looks like `https://<your-project>.supabase.co/auth/v1/callback`).
3. Copy the **Client ID** and **Client secret** into Supabase → **Authentication → Providers → Google**, and switch it on.

**Mobile number + code (SMS)**: this one costs money per SMS.
- Supabase → **Providers → Phone**: pick an SMS provider (Twilio Verify is the simplest to start with) and paste that provider's keys there.
- SMS to Indian numbers needs DLT registration of your sender and message. Your SMS provider walks you through it. Until this is done, guests can still use Google or email.

## 3b. Payments (Razorpay)

The database checks every payment itself, so it needs the Razorpay **Key Secret** too (the same one as in `.env.local`).
1. Supabase → **Integrations → Vault** (or search "Vault") → **Add new secret**.
2. Name: `razorpay_key_secret` (exactly). Secret: your Razorpay Key Secret. Save.
3. When you switch to live keys, open the same Vault secret and **edit** its value to the live secret (Vault allows each name once), and update Vercel (Production) to match.
If the secrets in Vault and Vercel / `.env.local` do not match, the Pay button says "Online payment is not set up correctly yet".

**Webhook** (Razorpay tells Tickkut about every payment, so a guest who closes the browser after paying still gets the ticket):
1. Make up a long random password for this (a password manager can do it). It is a new one, not the Key Secret. Never share it in chat.
2. Supabase → **Vault → Add new secret**. Name: `razorpay_webhook_secret` (exactly). Secret: that password. Save.
3. Razorpay dashboard, **Live mode** → **Account & Settings → Webhooks → Add new webhook**:
   - URL: `https://www.tickkut.com/api/razorpay/webhook` (with `www`)
   - Secret: the same password
   - Active events: only `payment.captured`
4. Razorpay → **Account & Settings → Payment capture**: set to **Automatic**. Otherwise payments are not collected and Razorpay sends the money back to the guest.

## 4. Connect this site

1. Supabase → **Project Settings → API** (or **API Keys**): copy the **Project URL** and the **anon / publishable** key. (Never use the `service_role` or secret key here.)
2. In this folder, copy `.env.example` to a new file `.env.local` and paste the two values after the `=` signs. Save.
3. Stop and start the site again (`npm run dev`). The footer note about sample events disappears, the menu shows a green **Live** dot, and Sign in works.

On Vercel later: **Project → Settings → Environment Variables**, add the same two names and values.

## 5. One deploy for the site and the database (do this once)

After this, you never paste SQL again for new changes. You push to GitHub (or Claude does, when you say so), and two things happen by themselves:
- **Vercel** publishes the new website.
- **Supabase** runs any **new** file in `supabase/migrations/` on your live database.

Supabase still runs your database on its own servers (that is what you pay Supabase for); you just never have to set it up by hand again. Free plans are fine for this.

**A. Tell Supabase what is already done** (only if you set this database up by pasting SQL, which you did)
1. Make sure every file in `supabase/migrations/` has been run in this project (the newest is `20261226000000_host_instagram.sql`).
2. Open `supabase/mark-existing-migrations.sql`, copy all of it, paste it into **SQL Editor → New query**, and press **Run**. It only writes down which files are done. It changes no data. If a file is missing, it stops with a message saying which one to run first.
3. Do this in the project the real site uses. If you have a separate test project, it needs its own run only if you connect it too.

**B. Connect Supabase to GitHub**
1. Supabase → your project → **Project Settings → Integrations → GitHub Integration → Authorize GitHub**, and allow access to the `mukulmodi8/tickkut` repository.
2. Choose the repository `mukulmodi8/tickkut`. **Working directory**: `.` (a single dot). **Production branch**: `main`.
3. Switch on **Deploy to production**, then press **Enable integration**.

**C. Connect Supabase to Vercel** (this fills in the keys for you)
1. Vercel → your Tickkut project → **Settings → Integrations → Browse Marketplace → Supabase → Add Integration**.
2. Pick **Specific Projects**, then your Tickkut Vercel project and the same Supabase project as in step B.
3. Vercel → Tickkut project → **Settings → Environment Variables**. If you added `NEXT_PUBLIC_SUPABASE_URL` or `NEXT_PUBLIC_SUPABASE_ANON_KEY` by hand earlier, **delete those two**. The integration's own ones replace them, and the site reads the integration's key first.
4. Vercel → **Deployments** → the newest one → **⋯ → Redeploy**, so the site picks up the keys.

The integration also stores some **secret** values in Vercel (`SUPABASE_SECRET_KEY`, `POSTGRES_PASSWORD` and similar). They stay on the server, and the website never reads or shows them. Keep two-step sign-in on for your Vercel, Supabase and GitHub accounts.

**What still stays by hand** (one-time setup that the GitHub integration does not copy):
- Vault secrets (`razorpay_key_secret`, `resend_api_key`), `supabase/cron.sql` and `supabase/email-setup.sql`.
- Everything under **Authentication** (Google, email templates, SMTP, URLs).

**When something goes wrong:** Supabase → **Project Settings → Integrations → GitHub** shows each run. If a new database file fails, Supabase undoes that file and changes nothing, and the website keeps working. Tell Claude what the message says. The site and the database update at about the same time. For a minute or so after a push, a brand-new feature may show "Something went wrong" until the database part has finished.

## If something does not work

Tell Claude what you see on the screen (not the keys). Common ones:
- "Google sign-in did not finish": the redirect URL in step 3 is missing or has a typo.
- No email code arrives: check spam, and the Magic Link template has `{{ .Token }}`.
- "Could not send the code" for phone: the SMS provider is not set up yet.
