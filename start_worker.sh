#!/usr/bin/env bash
# Run the kEngram worker (foreground): drains pending_embeddings, and — when a
# tagger provider is configured — pending_tags. Run ./start_stack.sh first and
# ./start_server.sh in another terminal.
#
# Config precedence (later wins): built-in defaults < ~/.config/kengram/kengram.toml
# < KENGRAM_* env. This script honors your config: if you have a kengram.toml it
# is used as-is. Without one, the script passes config/kengram.quickstart.toml,
# which matches the start_stack.sh containers (embedder on :11435, Postgres on
# :5432) and tags via a local Ollama (qwen3-coder:30b on :11434).
#
#   ./start_worker.sh            # embed, and tag per the config
#   ./start_worker.sh off        # embed only this run; tag jobs stay queued
#   KENGRAM_TAGGER__MODEL_NAME=… ./start_worker.sh   # one-off override (wins over the file)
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
kengram_worker=(cargo run --bin kengram -- ${config_args[@]+"${config_args[@]}"} worker)

# Force embed-only for this run, overriding whatever the config says. An empty
# provider is the silent-disable sentinel — the tag drainer never spawns, and
# queued tag jobs wait for a later run.
if [[ "${1:-}" == "off" ]]; then
  exec env KENGRAM_TAGGER__PROVIDER="" "${kengram_worker[@]}"
fi

exec "${kengram_worker[@]}"
