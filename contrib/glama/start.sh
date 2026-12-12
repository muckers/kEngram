#!/usr/bin/env bash
# Start kEngram over MCP stdio inside a self-contained container: a throwaway
# Postgres + pgvector in /tmp, the schema migrated, then `kengram stdio`.
#
# Built for Glama's MCP inspection, which runs `mcp-proxy -- <this script>`
# and grades the tools the server lists. It also works as a quick local
# trial. It is NOT a deployment: the database lives in /tmp and is gone when
# the container stops, and no embedder or tagger is configured, so search
# runs trigram-only and nothing is tagged. Production runs `kengram serve`
# against a real Postgres (see DEVELOPMENT.md).
#
# stdout carries the MCP protocol once `kengram stdio` starts, so everything
# this script does beforehand writes to stderr.
set -euo pipefail

PG_BIN="${PG_BIN:-$(ls -d /usr/lib/postgresql/*/bin | sort -V | tail -n 1)}"
PGDATA="${KENGRAM_PGDATA:-/tmp/kengram-pg}"
PGPORT="${KENGRAM_PGPORT:-5432}"
PGLOG="$PGDATA/postgres.log"

# Postgres refuses to run as root, so drop to the `postgres` user when root.
as_pg() {
  if [ "$(id -u)" = 0 ]; then
    runuser -u postgres -- "$@"
  else
    "$@"
  fi
}

{
  if [ ! -s "$PGDATA/PG_VERSION" ]; then
    mkdir -p "$PGDATA"
    [ "$(id -u)" = 0 ] && chown postgres:postgres "$PGDATA"
    as_pg "$PG_BIN/initdb" -D "$PGDATA" -U postgres --auth=trust --encoding=UTF8 >/dev/null
  fi
  as_pg "$PG_BIN/pg_ctl" -D "$PGDATA" -l "$PGLOG" -w \
    -o "-c listen_addresses=127.0.0.1 -c port=$PGPORT -k /tmp" start
  as_pg "$PG_BIN/psql" -h 127.0.0.1 -p "$PGPORT" -U postgres -tAc \
    "SELECT 1 FROM pg_database WHERE datname = 'kengram'" | grep -q 1 ||
    as_pg "$PG_BIN/createdb" -h 127.0.0.1 -p "$PGPORT" -U postgres kengram
} 1>&2

export KENGRAM_DATABASE__URL="postgres://postgres@127.0.0.1:$PGPORT/kengram"
# No embedder in this container: point at a closed port with a short timeout
# so search falls straight back to the trigram leg. No tagger either.
export KENGRAM_EMBEDDER__ENDPOINT="${KENGRAM_EMBEDDER__ENDPOINT:-http://127.0.0.1:9/v1}"
export KENGRAM_EMBEDDER__TIMEOUT_SECONDS="${KENGRAM_EMBEDDER__TIMEOUT_SECONDS:-2}"
export KENGRAM_TAGGER__PROVIDER="${KENGRAM_TAGGER__PROVIDER:-}"

kengram migrate 1>&2
exec kengram stdio
