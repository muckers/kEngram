#!/usr/bin/env bash
# Run the kEngram MCP server (foreground): MCP at /mcp, web UI at /. Run
# ./start_stack.sh first (Postgres must be up). Pair with ./start_worker.sh in a
# second terminal to drain the embed (and tag) queues.
#
# Honors your config. If ~/.config/kengram/kengram.toml exists it is used as-is
# (plus any KENGRAM_* env overrides). Otherwise the script passes
# config/kengram.quickstart.toml, which matches the containers start_stack.sh
# runs: server on 127.0.0.1:8081, embedder on :11435, TEI reranker on :8080.
# Builds are offline by default (.cargo/config.toml sets SQLX_OFFLINE), so no
# DATABASE_URL is needed to compile.
set -euo pipefail

# Run from the repo root wherever the script is called from (cargo needs it).
# >/dev/null guards against CDPATH making `cd` print a path.
repo="$(cd -- "$(dirname -- "$0")" >/dev/null && pwd)"
cd "$repo"

config_args=()
if [[ ! -f "${HOME}/.config/kengram/kengram.toml" ]]; then
  config_args=(--config "$repo/config/kengram.quickstart.toml")
fi

# ${arr[@]+...} keeps an empty array safe under `set -u` on bash 3.2 (macOS).
exec cargo run --bin kengram -- ${config_args[@]+"${config_args[@]}"} serve
