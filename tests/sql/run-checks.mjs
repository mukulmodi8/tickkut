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
  path.join(here, "90-rules-check.sql"), path.join(here, "91-bookings-check.sql"), path.join(here, "92-enquiries-check.sql"), path.join(here, "93-host-tools-check.sql"), path.join(here, "94-audit-fixes-check.sql"), path.join(here, "97-payments-check.sql"),
  // the sample data you can paste into Supabase must load, show up, and remove cleanly
  path.join(mig, "..", "sample-data.sql"), path.join(here, "95-sample-data-check.sql"),
  // run it a second time: it must clear its own earlier rows instead of failing on duplicates
  path.join(mig, "..", "sample-data.sql"), path.join(here, "95-sample-data-check.sql"),
  path.join(mig, "..", "remove-sample-data.sql"), path.join(here, "96-sample-removed-check.sql")];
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
await client.end();
console.log(failed ? "SOME CHECKS FAILED" : "ALL CHECKS PASSED");
process.exit(failed ? 1 : 0);
