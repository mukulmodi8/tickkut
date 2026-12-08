// Builds the one-paste setup files for a NEW empty Supabase project:
//   supabase/full-setup.generated.sql  = migrations + cron.sql + sample-data.sql
//   supabase/demo-setup.generated.sql  = the same + demo-extras.sql (demo copy only: hosts are approved straight away)
// Run after adding a migration: node scripts/build-setup-files.mjs
import { readFileSync, readdirSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const sb = path.join(path.dirname(fileURLToPath(import.meta.url)), "..", "supabase");
const read = (rel) => `-- ======================== supabase/${rel} ========================\n${readFileSync(path.join(sb, rel), "utf8").replace(/\r\n/g, "\n").trimEnd()}\n`;
const migrations = readdirSync(path.join(sb, "migrations")).filter((f) => f.endsWith(".sql")).sort().map((f) => read(`migrations/${f}`));

// Last part of both files: records every migration as done, so the Supabase GitHub integration
// ("Deploy to production") later runs only NEW migration files on this database.
const files = readdirSync(path.join(sb, "migrations")).filter((f) => f.endsWith(".sql")).sort();
const history = `-- ======================== migration history (for the automatic deploy) ========================
create schema if not exists supabase_migrations;

create table if not exists supabase_migrations.schema_migrations (version text not null primary key, statements text[], name text);

insert into supabase_migrations.schema_migrations (version, name) values
${files.map((f) => `  ('${f.slice(0, 14)}', '${f.slice(15, -4)}')`).join(",\n")}
on conflict (version) do nothing;
`;

const head = (what) => `-- Tickkut: the whole database in one paste, for a NEW empty Supabase project${what}.
-- Made by scripts/build-setup-files.mjs from supabase/migrations/*.sql + cron.sql + sample-data.sql. Do not edit: change those files instead.
`;
const full = [head(""), "-- Remove the sample events before launch with supabase/remove-sample-data.sql.\n", ...migrations, read("cron.sql"), read("sample-data.sql"), history];
writeFileSync(path.join(sb, "full-setup.generated.sql"), full.join("\n\n"));
const demo = [head(" (the DEMO copy)"), "-- DEMO ONLY: ends with demo-extras.sql, which approves every new host straight away. Never use it for the real site.\n",
  ...migrations, read("cron.sql"), read("sample-data.sql"), read("demo-extras.sql"), history];
writeFileSync(path.join(sb, "demo-setup.generated.sql"), demo.join("\n\n"));
console.log(`wrote full-setup.generated.sql and demo-setup.generated.sql (${migrations.length} migrations)`);
