// Turns scripts/seed/seed.json into SQL you can paste into the Supabase SQL editor to try the site with sample events.
//   node scripts/seed/make-sql.mjs
// Writes supabase/sample-data.sql and supabase/remove-sample-data.sql. Run the remove file before launch.
// Sample accounts use @sample.tickkut.invalid emails (".invalid" can never receive mail) and cannot sign in.
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const seed = JSON.parse(readFileSync(join(root, "scripts", "seed", "seed.json"), "utf8"));
const q = (v) => (v == null ? "null" : `'${String(v).replace(/'/g, "''")}'`);
const arr = (a) => `array[${a.map(q).join(", ") || ""}]::text[]`;
const id = (k) => `md5('tickkut-sample-${k}')::uuid`;

const out = [
  "-- SAMPLE DATA for trying Tickkut. Made by scripts/seed/make-sql.mjs from scripts/seed/seed.json.",
  "-- Paste into Supabase > SQL editor > Run, AFTER the migration. Remove it before launch with remove-sample-data.sql.",
  "-- Safe to run again: it first removes the sample rows from an earlier run.",
  "begin;",
];
for (const h of seed.hosts) {
  out.push(`insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  values ('00000000-0000-0000-0000-000000000000', ${id("user-" + h.slug)}, 'authenticated', 'authenticated', ${q(`${h.slug}@sample.tickkut.invalid`)}, jsonb_build_object('full_name', ${q(h.name)}), now(), now());`);
  out.push(`insert into public.hosts (id, profile_id, slug, public_name, about, city, status, verified_at, avatar_colors)
  values (${id("host-" + h.slug)}, ${id("user-" + h.slug)}, ${q(h.slug)}, ${q(h.name)}, ${q(h.about)}, ${q(h.city)}, ${h.verified ? "'approved', now()" : "'pending', null"}, ${arr(h.colors)});`);
}
for (const e of seed.events) {
  const host = seed.hosts.find((h) => h.slug === e.host);
  out.push(`insert into public.events (id, code, slug, host_id, title, tagline, about, kind, category, city, area, venue_name, venue_is_private, colors,
    duration_min, language, age_limit, learn, included, status, privacy, max_per_booking, guest_questions, announce_text)
  values (${id("ev-" + e.id)}, ${q(e.code)}, ${q(e.slug)}, ${id("host-" + e.host)}, ${q(e.title)}, ${q(e.tagline)}, ${q(e.about)}, ${q(e.kind)}, ${q(e.category)}, ${q(host.city)},
    ${q(e.area)}, ${q(e.venueName)}, ${e.venueIsPrivate}, ${arr(e.colors)}, ${e.durationMin}, ${q(e.language)}, ${q(e.ageLimit)}, ${arr(e.learn)}, ${arr(e.included)},
    ${q(e.status)}, ${q(e.privacy)}, ${e.maxPerBooking}, ${q(JSON.stringify(e.guestQuestions ?? []))}::jsonb, ${q(e.announceText ?? null)});`);
  if (e.venueIsPrivate) out.push(`insert into public.event_secrets (event_id, full_address) values (${id("ev-" + e.id)}, 'Sample address (shown only on confirmed tickets)');`);
  e.tiers.forEach((t, i) => out.push(`insert into public.tiers (event_id, name, price_paise, note, sort) values (${id("ev-" + e.id)}, ${q(t.name)}, ${t.price * 100}, ${q(t.note ?? null)}, ${i});`));
  for (const s of e.sessions) {
    out.push(`insert into public.sessions (event_id, starts_at, capacity)
  values (${id("ev-" + e.id)}, (((now() at time zone 'Asia/Kolkata')::date + ${s.day}) + time ${q(s.time)}) at time zone 'Asia/Kolkata', ${s.capacity});`);
  }
}
// Keyed on auth.users (the sample emails always live there), so it works whatever the profile rows hold.
const SAMPLE_USERS = "select id from auth.users where email like '%@sample.tickkut.invalid'";
const removeSql = [
  // test bookings on sample events go too (bookings keep their event, so they must be removed first)
  `delete from public.bookings where event_id in (select e.id from public.events e join public.hosts h on h.id = e.host_id where h.profile_id in (${SAMPLE_USERS}));`,
  `delete from public.events where host_id in (select id from public.hosts where profile_id in (${SAMPLE_USERS}));`,
  `delete from public.hosts where profile_id in (${SAMPLE_USERS});`,
  "delete from auth.users where email like '%@sample.tickkut.invalid';",
];
writeFileSync(join(root, "supabase", "remove-sample-data.sql"), [
  "-- Removes everything sample-data.sql added (run before launch). Real hosts and events are not touched.",
  "begin;", ...removeSql, "commit;", "",
].join("\n"));
out.splice(out.indexOf("begin;") + 1, 0, ...removeSql);
out.push("commit;", "");
writeFileSync(join(root, "supabase", "sample-data.sql"), out.join("\n"));
console.log(`Wrote supabase/sample-data.sql (${seed.hosts.length} hosts, ${seed.events.length} events) and supabase/remove-sample-data.sql`);
