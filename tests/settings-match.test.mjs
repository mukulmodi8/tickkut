// The database charges and enforces the numbers in app_settings; the policy pages print them from lib/site.ts.
// This checks the two agree, so the terms never promise a different fee or limit than the site applies.
// (It reads the migration defaults. If you change a value in Supabase itself, change lib/site.ts too.)
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const site = readFileSync(new URL("../lib/site.ts", import.meta.url), "utf8");
// the fee numbers live in the two fee migrations, the rest in the first one
const sql = ["20261204000000_init.sql", "20261215000000_fee_rules.sql", "20270103000000_fee_above_1000.sql"]
  .map((f) => readFileSync(new URL(`../supabase/migrations/${f}`, import.meta.url), "utf8")).join("\n");

const fromSite = (name) => Number(site.match(new RegExp(`\\b${name}:\\s*([0-9.]+)`))?.[1]);
const fromSql = (name) => Number(sql.match(new RegExp(`\\b${name}\\s+[a-z0-9(),]+\\s+not null default ([0-9.]+)`))?.[1]);

const pairs = [
  ["feePercent", "fee_percent", 1],
  ["feeCheapPercent", "fee_cheap_percent", 1],
  ["feeFloorRupees", "fee_floor_paise", 100],
  ["feeLowestRupees", "fee_lowest_paise", 100],
  ["feeMaxRupees", "fee_max_paise", 100],
  ["feeAboveFromRupees", "fee_above_from_paise", 100],
  ["feeAbovePercent", "fee_above_percent", 1],
  ["gatewayFeePercent", "gateway_fee_percent", 1],
  ["payoutDaysAfterEvent", "payout_days_after_event", 1],
  ["holdMinutes", "hold_minutes", 1],
  ["newHostEventLimit", "new_host_event_limit", 1],
  ["newHostSalesLimitRupees", "new_host_sales_limit_paise", 100],
  ["ratingDays", "rating_days", 1],
  ["ratingMinShow", "rating_min_show", 1],
  ["hostListDays", "host_list_days", 1],
  ["personalDataDays", "personal_data_days", 1],
  ["interestKeepDays", "interest_keep_days", 1],
  ["approvalPayHours", "approval_pay_hours", 1],
];

// "I'm interested" consent: the database saves its own copy of the words for each version (consent_texts)
test("lib/site.ts interest consent words and version are in consent_texts", () => {
  const mig = readFileSync(new URL("../supabase/migrations/20261210000000_security_fixes.sql", import.meta.url), "utf8");
  const words = site.match(/interestConsentText:\s*"([^"]+)"/)?.[1], version = site.match(/interestConsentVersion:\s*"([^"]+)"/)?.[1];
  assert.ok(words && version, "could not read the consent words or version");
  assert.ok(mig.includes(`('${version}', '${words}')`), `consent_texts has no row ('${version}', '${words}')`);
});

// Booking emails are written by the database with app_settings.site_url; the site itself uses SITE.url.
test("lib/site.ts url matches app_settings.site_url", () => {
  const mig = readFileSync(new URL("../supabase/migrations/20261218000000_booking_emails.sql", import.meta.url), "utf8");
  // the real address is the fallback in `url: process.env.NEXT_PUBLIC_SITE_URL ... || "https://..."` (the demo copy overrides it)
  const url = site.match(/\burl:[^\n]*?"(https:[^"]+)"/)?.[1], col = mig.match(/site_url text not null default '([^']+)'/)?.[1];
  assert.ok(url && col, "could not read SITE.url or site_url");
  assert.equal(url, col);
});

for (const [js, col, scale] of pairs) {
  test(`lib/site.ts ${js} matches app_settings.${col}`, () => {
    const a = fromSite(js), b = fromSql(col);
    assert.ok(Number.isFinite(a) && Number.isFinite(b), `could not read ${js} or ${col}`);
    assert.equal(a * scale, b);
  });
}
