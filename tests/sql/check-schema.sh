#!/usr/bin/env bash
# Checks the Supabase migration and the security rules on a throwaway local Postgres (no Supabase account needed).
# Usage: bash tests/sql/check-schema.sh <postgres bin folder> <node_modules folder that has "pg"> [scratch folder]
set -euo pipefail
BIN="$1"; MODS="$2"; WORK="${3:-$(mktemp -d)}"; HERE="$(cd "$(dirname "$0")" && pwd)"; PORT=55439
rm -rf "$WORK/db"; mkdir -p "$WORK"
"$BIN/initdb" -D "$WORK/db" -U postgres -A trust -E UTF8 --no-locale > "$WORK/initdb.log"
"$BIN/pg_ctl" -D "$WORK/db" -o "-p $PORT -c listen_addresses=localhost" -l "$WORK/server.log" -w start > /dev/null
trap '"$BIN/pg_ctl" -D "$WORK/db" -m fast stop > /dev/null' EXIT
NODE_PATH="$MODS" node "$HERE/run-checks.mjs" "postgres://postgres@localhost:$PORT/postgres"
