# Tests

## Business rules
`business-rules.test.mjs` lists every rule from the first Tickkut site as a to-do test, grouped by build phase.
Run `npm test` to see the list. When a phase is built, turn its to-dos into real tests.

## Database rules (works today, no Supabase account needed)
`sql/` checks the Supabase migration on a throwaway local Postgres: who can see what (row-level security),
no overselling, invite codes, the new-host limit and the interest list.

```
bash tests/sql/check-schema.sh <postgres bin folder> <node_modules folder that contains "pg">
```

On this PC, Paperclip's install already has both:

```
NM="C:/Users/pc/AppData/Local/npm-cache/_npx/0aa74679bec75e15/node_modules"
bash tests/sql/check-schema.sh "$NM/@embedded-postgres/windows-x64/native/bin" "$NM"
```
`00-supabase-stub.sql` fakes the few Supabase parts (auth.users, auth.uid(), the anon/authenticated roles); it is never run on Supabase.
