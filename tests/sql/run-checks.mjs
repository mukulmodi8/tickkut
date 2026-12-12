// Runs the migration + rule checks against a local throwaway Postgres (see check-schema.sh).
// Needs the "pg" package on NODE_PATH. Prints PASS/FAIL lines.
import { readFileSync, readdirSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
const pg = require("pg");
const here = path.dirname(fileURLToPath(import.meta.url));
const mig = path.join(here, "..", "..", "supabase", "migrations");
const files = [path.join(here, "00-supabase-stub.sql"),
  ...readdirSync(mig).filter((f) => f.endsWith(".sql")).sort().map((f) => path.join(mig, f)),
  path.join(here, "90-rules-check.sql"), path.join(here, "91-bookings-check.sql"), path.join(here, "92-enquiries-check.sql"), path.join(here, "93-host-tools-check.sql"), path.join(here, "94-audit-fixes-check.sql"), path.join(here, "97-payments-check.sql"), path.join(here, "98-booking-fixes-check.sql"), path.join(here, "99-security-fixes-check.sql"), path.join(here, "9a-seo-check.sql"), path.join(here, "9b-invite-once-check.sql"), path.join(here, "9c-guest-list-check.sql"), path.join(here, "9d-question-types-check.sql"), path.join(here, "9e-fee-rules-check.sql"), path.join(here, "9f-unverified-hosts-check.sql"), path.join(here, "9g-booking-emails-check.sql"), path.join(here, "9h-owner-admin-check.sql"), path.join(here, "9i-booking-phone-check.sql"), path.join(here, "9j-been-before-check.sql"), path.join(here, "9k-host-instagram-check.sql"), path.join(here, "9l-super-admin-check.sql"), path.join(here, "9n-profile-edit-check.sql"), path.join(here, "9o-late-booking-check.sql"), path.join(here, "9p-ratings-check.sql"), path.join(here, "9q-ticket-phases-check.sql"), path.join(here, "9r-event-posters-check.sql"), path.join(here, "9s-delete-draft-check.sql"), path.join(here, "9t-kind-lock-host-drafts-check.sql"), path.join(here, "9u-booking-opens-check.sql"), path.join(here, "9v-razorpay-webhook-check.sql"),
  // the sample data you can paste into Supabase must load, show up, and remove cleanly
  path.join(mig, "..", "sample-data.sql"), path.join(here, "95-sample-data-check.sql"),
  // run it a second time: it must clear its own earlier rows instead of failing on duplicates
  path.join(mig, "..", "sample-data.sql"), path.join(here, "95-sample-data-check.sql"),
  // the /admin button removes it; then the paste-in script must still run cleanly
  path.join(here, "9m-sample-admin-check.sql"), path.join(here, "96-sample-removed-check.sql"),
  path.join(mig, "..", "remove-sample-data.sql"), path.join(here, "96-sample-removed-check.sql"),
  // the one-time "already done" marker for the automatic deploy: run twice, must not fail or duplicate
  path.join(mig, "..", "mark-existing-migrations.sql"), path.join(mig, "..", "mark-existing-migrations.sql"), path.join(here, "9y-migration-history-check.sql")];
const client = new pg.Client({ connectionString: process.argv[2] });
await client.connect();
client.on("notice", (n) => console.log(n.message));
let failed = false;
for (const f of files) {
  // run statement groups separated by blank lines, so one failing check does not stop the rest
  for (const stmt of readFileSync(f, "utf8").split(/;\r?\n\s*\r?\n/).map((s) => s.trim()).filter((s) => s && !/^(--[^\n]*\n?)+$/.test(s))) {
    try { await client.query(stmt + ";"); }
    catch (e) { failed = true; console.log(`ERROR in ${path.basename(f)}: ${e.message}\n   ${stmt.split("\n").find((l) => !l.startsWith("--"))?.slice(0, 100)}`); }
  }
}
// Two taps at the same moment: the second booking must wait for the first and then see the per-person limit.
{
  const uid = "97979797-9797-9797-9797-979797979797", sess = "5e550000-0000-0000-0000-000000009701", tier = "7e000000-0000-0000-0000-000000009701";
  await client.query(`insert into auth.users (id, email) values ('${uid}', 'race@example.com');
    insert into public.events (id, code, slug, host_id, title, kind, category, city, area, status, privacy, max_per_booking) values
      ('eeeeeeee-0000-0000-0000-000000009701', 'race97code', 'race-test', 'aaaaaaaa-0000-0000-0000-000000000001', 'Race Test', 'event', 'Meetups', 'Jabalpur', 'Civil Lines', 'published', 'public', 2);
    insert into public.sessions (id, event_id, starts_at, capacity) values ('${sess}', 'eeeeeeee-0000-0000-0000-000000009701', now() + interval '3 days', 50);
    insert into public.tiers (id, event_id, name, price_paise) values ('${tier}', 'eeeeeeee-0000-0000-0000-000000009701', 'Free', 0);`);
  const tab = [];
  for (let i = 0; i < 2; i++) {
    const c = new pg.Client({ connectionString: process.argv[2] });
    await c.connect();
    await c.query(`set role authenticated; select set_config('request.jwt.claim.sub', '${uid}', false);`);
    tab.push(c);
  }
  const book = (c) => c.query(`select public.start_booking('${sess}', '[{"tier_id":"${tier}","qty":2}]', '{}', null, 'v1')`);
  await tab[0].query("begin");
  await book(tab[0]);
  let second = "waiting";
  const p2 = book(tab[1]).then(() => { second = "booked"; }, (e) => { second = e.message; });
  await new Promise((r) => setTimeout(r, 500));
  const waited = second === "waiting";
  await tab[0].query("commit");
  await p2;
  if (waited && second === "over_limit") console.log("PASS two bookings at the same moment cannot pass the per-person limit");
  else { failed = true; console.log(`FAIL race: second booking ${waited ? "" : "did not wait, "}ended with "${second}"`); }
  for (const c of tab) await c.end();
}
await client.end();
console.log(failed ? "SOME CHECKS FAILED" : "ALL CHECKS PASSED");
process.exit(failed ? 1 : 0);
