# Tickkut

Book workshops and local events (Jabalpur first, Bhopal next).
Built with **Next.js** (the website) and **Supabase** (database + sign-in), made to run on **Vercel**.

This is the clean rebuild. The first site (`projects/bookkiya`) stays as it is, for reference only.

## Run it on this PC

1. Open a terminal in this folder (`projects/tickkut-app`).
2. First time only: `npm install`
3. Start it: `npm run dev`
4. Open http://localhost:5500

In Claude Code you can also start the `tickkut-app` preview (it is in `.claude/launch.json`).

Without Supabase keys, `npm run dev` shows a few **sample events** from `scripts/seed/seed.json`, so you can see the pages.
A real (production) build never shows sample events: without keys it simply shows "no events yet".

Other commands:

| Command | What it does |
|---|---|
| `npm run build` | Builds the site the way Vercel will. If this passes, Vercel will accept it. |
| `npm test` | Lists the business rules still to build as tests (54 to-dos). |
| `npm run typecheck` | Checks the code for type mistakes. |

## What phase 1 covers (done)

- The Tickkut look, matched to the first site (`projects/bookkiya`): red / yellow / maroon colours, Be Vietnam Pro headings, Roboto text, Bricolage Grotesque logo, the pouch + tick┊kut logo, favicon. Phone-first, light and dark (follows the phone's setting).
- **Header**: search box (filters as you type), city picker (Jabalpur live; Bhopal, Indore, Gwalior, Ujjain "coming soon"), Sign in, section links, "Live" dot once Supabase is connected.
- **Home**: "Run a workshop or event?" banner, featured slider, "Dates announced soon" strip, events with When / Category filters and a result count, "What can you host?" tiles and steps.
- **Workshops** and **Local events** tabs.
- **Event page** `/events/<name>`: booking box first on phones (dates with spots left, ticket types, ticket total; the convenience fee (10% of the price, ₹12 to ₹99, then ₹99 + 3% of the part above ₹1,000, plus Razorpay's cut) shows only at checkout and in the host agreement, never on guest pages; the button says "Booking opens soon"), Report link, Share button, "Before you book" rules and cancellation policy, host and venue. Coming-soon events show "I'm interested" with the consent tick (not saved yet).
- **Host questions (optional)**: a host can switch on "Ask guests a few questions" (up to 5: yes/no, short answer, number, pick one; e.g. Instagram ID, age, veg or non-veg). Off by default. Sensitive questions (ID numbers, bank details, passwords, religion, caste, health) are refused, guests see who gets the answers, and answers are deleted 90 days after the event. In phase 1 the questions show in the booking box (try Wheel Pottery or the Rooftop House Party) but answers are not saved yet.
- **Short link** `/e/<code>`: public events forward to their page; **link-only** (private) events open only here, with an invite-code box, and are hidden from search engines.
- **Host page** `/h/<name>`.
- **Policy pages** `/policies/terms`, `host-terms`, `privacy`, `refunds`, `contact` (moved out of the old app.js and updated for Google / email sign-in, the interest list and private events). They are drafts: have a lawyer or CA read them.
- **Animations**: poster glare on hover (mouse only), rotating "Book now:" line, ticket tear-off stub (ready for the ticket page; preview it at `/dev/fx` while running `npm run dev`).
- **Database design** for the whole plan: `supabase/migrations/20261204000000_init.sql` (hosts, events with public / link-only / approval, sessions, ticket tiers, seat holds, bookings, join requests, invites, ratings, reports, interest list with consent) with row-level security, checked by `tests/sql`.
- **Rules to test later**: `tests/business-rules.test.mjs`.

## Folder map

| Folder | What is in it |
|---|---|
| `app/` | The pages (each folder = a web address). |
| `components/` | Building blocks: header, logo, event card, booking box, animations (`fx/`). |
| `content/policies/` | The policy texts, one file each. |
| `lib/` | Settings (`site.ts`: fee, limits, cities), formatting, and `data/` (where pages get events from). |
| `styles/` | The look, split by area. |
| `supabase/` | The database design (`migrations/`) and the nightly clean-up job (`cron.sql`). |
| `scripts/seed/` | Sample events for local development only. |
| `tests/` | Rule checks. |

## What you need to do later (only you can)

Nothing here needs money yet. Do these when we start phase 2:

1. **GitHub**: create a free account and an empty **private** repository called `tickkut-app`. Then push this folder (it already has its own git history; nothing is committed yet).
2. **Supabase**: follow **`SUPABASE-SETUP.md`** (project in Mumbai, tables, sign-in settings for Google / email / SMS, keys).
3. **Vercel**: create an account, "Import" the GitHub repository. Framework: Next.js (found by itself).
4. **Keys**: easiest is to let Vercel fill them in (see **SUPABASE-SETUP.md, step 5**: one deploy for the site and the database). Or copy the **Project URL** and the **anon public** key from Supabase → Project settings → API and paste them yourself:
   - on Vercel: Project → Settings → Environment Variables, as `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_ANON_KEY`;
   - on this PC: copy `.env.example` to `.env.local` and fill in the same two lines.
   Never paste the **service_role** key anywhere in this project, and never share keys in chat.

Before selling real tickets: Vercel **Pro** (the free Hobby plan is for non-commercial use) and Supabase **Pro** (the free plan pauses when idle and has no backups).

## Phase 2 (database + sign-in): built, waiting for your Supabase project

- **Sign in / sign up** (`/signin`): Continue with Google, mobile number + SMS code, or email code. New people get an account the first time; people without a name are asked for one. Pages: `/signin`, `/signin?as=signup`, `/signin?as=host`.
- **Signed in**: the header shows your first name (links to **Your account** `/account`: details, add and verify a mobile number, events you are waiting for with **Stop messages**, sign out). **My bookings** knows you (tickets arrive in phase 3).
- **Hosts**: For hosts → Sign up as a host → sign in → verify mobile → host profile (`/host/apply`), saved as "pending" until you verify them. Creating events comes in phase 5.
- **I'm interested** is saved with the consent tick, its exact words and version (proof of consent).
- **Sample data for Supabase**: `supabase/sample-data.sql` (and `remove-sample-data.sql`), made from `scripts/seed/seed.json` by `node scripts/seed/make-sql.mjs`.
- Until the keys are set, everything works as before with the local sample events, and the sign-in buttons show "switches on soon".

Later phases: 3 bookings, seat holds and live seats · 4 Razorpay payments and refunds · 5 host tools (create events, private events, door check-in) · 6 ratings, reports, owner page, reminders.
