# Changelog

All notable changes to kEngram are documented here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.6.1] — 2026-12-12

The first release with prebuilt binaries: static Linux binaries (x86_64,
arm64) and a macOS arm64 binary, built by GitHub Actions from this tag, each
with a `SHA256SUMS` entry and a signed build-provenance attestation. The
README quick start also works on a fresh checkout now; it had depended on
the author's own config. No migrations, no config-format changes, no wire
change on `/mcp`.

**Upgrade note:** nothing to migrate. Swap the binary and restart. The macOS
binary is not notarized yet: after a browser download, run
`xattr -d com.apple.quarantine kengram` once (`curl` downloads are
unaffected).

### Added
- **Prebuilt release binaries.** `.github/workflows/release.yml` builds
  kengram on GitHub Actions when a `v*` tag is pushed: static musl binaries
  for Linux x86_64 and arm64, and macOS arm64. Each archive ships with a
  `SHA256SUMS` entry and a signed build-provenance attestation
  (`gh attestation verify … --repo muckers/kEngram`), and lands on a draft
  release for a person to publish. Third-party actions are pinned to commit
  SHAs, there are no build caches, and each job gets only the permissions it
  uses. macOS signing and notarization switch on once the Apple secrets are
  added. The README covers download and verification; DEVELOPMENT.md has
  the release checklist.

### Fixed
- **The quick start works on a fresh checkout.** With no
  `~/.config/kengram/kengram.toml`, it depended on built-in defaults that
  didn't match the containers `start_stack.sh` runs:
  - `kengram serve` defaulted to `:8080`, which the TEI reranker container
    already owns;
  - the embedder pointed at a host Ollama on `:11434` instead of the
    `ollama-embed` container on `:11435`;
  - the reranker was never enabled;
  - the server never queued tag jobs, so the worker's default tagging did
    nothing.

  `start_server.sh` and `start_worker.sh` now pass the new
  `config/kengram.quickstart.toml` when no home config exists, and a test
  pins it to the compose stack. Setups with a `kengram.toml` are unchanged;
  without one, any `KENGRAM_*` env vars you set still win, but unset keys now
  take the quick-start values instead of the built-in defaults. The scripts
  also `cd` to the repo root, so they work from any directory.

### Changed
- **README quick start rewritten.** It opens with what kengram needs
  (Postgres + pgvector required, an embedder for semantic search, reranker
  and tagger optional). Prerequisites shrink to Docker and Rust:
  `kengram migrate` replaces `sqlx migrate run`, and tagging, with its
  ~18 GB model, is an optional later step. Claude Desktop can launch
  `kengram stdio` directly instead of going through the `mcp-remote` bridge.
  DEVELOPMENT.md matches.
- **Removed the unused `tokio-cron-scheduler` workspace dependency,** which
  fresh toolchains warned about on every build.
- **Smaller Glama inspection image** (2.41 GB → 1.54 GB): `contrib/glama/`
  installs, uses, and deletes the Rust toolchain in one build step.

## [0.6.0] — 2026-12-12

kEngram gains a second transport: `kengram stdio` serves the same tools
over stdin/stdout to a client that launches it as a child process, which is
how Glama's MCP directory inspects servers (and how stdio-only clients
connect). A recipe in `contrib/glama/` runs it in a self-contained container.
Logs move to stderr for every command, and the two weakest tool descriptions
are rewritten. No migrations, no config changes, no wire change on `/mcp`.

**Upgrade note:** nothing to migrate. Logs now go to stderr instead of stdout;
under systemd both streams reach the journal, so nothing changes there, but
any script that read logs from kengram's stdout should read stderr.

### Added
- **`kengram stdio`: MCP over stdin/stdout.** Serves the same tools as
  `kengram serve` to one client that launches kengram as a child process
  (stdio-only MCP clients, Glama's directory inspection). No HTTP listener,
  no web UI, no wire change on `/mcp`.
- **`contrib/glama/`: a self-contained inspection recipe.** `start.sh` starts
  a throwaway Postgres + pgvector in `/tmp`, migrates, and runs
  `kengram stdio` with no embedder or tagger; the README lists the values for
  Glama's admin Dockerfile form.

### Changed
- **Clearer `recent_thoughts` and `get_thought` tool descriptions.** Each now
  says when to use it (and when to use another tool), what it returns, and
  its edge cases (retracted thoughts, unknown IDs). Only the text agents see
  in `tools/list` changed; arguments, behavior and output are the same.
- **Logs go to stderr for every command** (previously stdout), so stdout is
  free for the stdio protocol and for report output (`stats`, `audit`, …).
  systemd captures both streams, so journald output is unchanged; anything
  that piped kengram's stdout to read logs should read stderr instead.

### Fixed
- **`--config` help text.** It said the flag "overrides" the home config,
  which reads as replacement; the files are layered (keys in the `--config`
  file win, keys it omits keep the home file's values, `KENGRAM_*` env vars
  override both), as DEVELOPMENT.md already described.

## [0.5.0] — 2026-12-06

Tagger prompts become a file edit instead of a code change, and every tag
now records which prompt produced it. The release also adds an opt-in v17b
prompt and the `[tagger].reasoning_effort` option, and draws real connector
lines in the web scope tree. One migration (`0013`, a nullable column); the
bundled prompt is unchanged, so existing tags stay comparable and no retag
is required.

**Upgrade note:** migration `0013` adds one nullable column
(`thoughts.tags_extractor_prompt_sha`). Run `kengram backup`, then
`kengram migrate`, before starting the new binary: `serve`, `worker` and
`tag` read the column. No retag is needed; existing tags keep their
provenance, and the bundled prompt is unchanged (v16).

### Added
- **Tagger prompts from files, with a user-message template.**
  `[tagger].user_template_file` (env `KENGRAM_TAGGER__USER_TEMPLATE_FILE`)
  joins the existing `system_prompt_file`: the user message becomes a
  template with exactly one `{{thought}}` placeholder (startup fails
  otherwise). The bundled default is still the bare thought. A custom
  template counts as a custom prompt for provenance binding, so it needs a
  `model_version` other than the bundled one. Eval arms take
  `user_template_file` too.
- **Prompt-hash provenance.** Every tag write stamps
  `tags_extractor_prompt_sha`: 12 hex characters of SHA-256 over the system
  prompt plus the user template, before per-scope vocabulary is appended.
  `kengram tag --rerun` also selects thoughts tagged under a different
  prompt sha (NULL is left alone). `kengram stats` gains a "Tagged by"
  breakdown (model, version, prompt sha); `get_thought` provenance, tag
  snapshots and eval reports carry the sha, and the worker logs it at
  startup.
- **Prompt v17b, opt-in** (`eval/prompts/v17b/`): wraps the thought as data
  to tag, which removed structured-output failures where a model answered a
  discussion-style thought instead of tagging it, and tightens
  `action_items` and `dates_mentioned`. On golden-v1 it raised action-item
  F1 and dates on both models tested, with kind unchanged or better (table
  in `docs/tagger-improvements.md`). To use it, point `system_prompt_file`
  and `user_template_file` at those files and set `model_version = 17`.
- **`[tagger].reasoning_effort`** (env `KENGRAM_TAGGER__REASONING_EFFORT`),
  sent as the chat request's `reasoning_effort` for the OpenAI-compatible
  tagger. Opt-in; omitted from the request when unset (#17).

### Changed
- **The web `/scopes` tree now draws real connector lines.** Indentation
  is bridged by continuous 1px CSS rails + elbows per nesting level
  (box-drawing characters never join into continuous lines once rows have
  padding/line-height), with one left-aligned ▸/▾ toggle column before
  the connector. Counts render the CLI way: whole-subtree rollup
  right-aligned in one number column with the own-count parens beside it
  (`296` `(280)`) — label widths are computed per node server-side so the
  numbers align absolutely at every depth, and per-level indent is exact
  `ch` steps in the monospaced tree. The rails/elbows draw in their own
  `--tree-line` color — at 1px hairlines the card `--border` tone is nearly
  invisible against the page background (~1.4:1 contrast). Presentation-only.

## [0.4.1] — 2026-11-11

Post-0.4.0 polish for the human-facing surfaces and the nightly window: the
dotted scope hierarchy now renders as a tree in `kengram stats` and in the
web scope browser (collapsible there), and the nightly tagger systemd unit
stops reporting a false failure every morning. No schema, wire-shape, or
config changes — drop-in upgrade, no migration.

### Changed
- **`kengram stats` Scopes section is now an indented scope tree.** The flat
  most-recently-used scope list is rebuilt in the CLI into a box-drawing tree
  over the dotted hierarchy (alphabetical at every level; ancestors no
  thought sits at directly render as branch-only nodes). The headline count
  is the **whole-subtree rollup**, with the exact scope's own count in parens
  when smaller (`tech 296 (280)`), so rescoped taxonomies read at a glance.
  `--top-scopes N` now keeps the N largest subtrees (was: N most-recently-
  used); pruned siblings collapse to `… (+M scopes, K thoughts)` lines.
  Presentation-only: `list_scopes`, the `corpus_stats` wire shape, and the
  web `/stats` page are unchanged.
- **The web `/scopes` browser is now a collapsible scope tree.** The flat
  full-scope list is replaced by the same dotted-hierarchy view as the CLI
  Scopes tree: alphabetical at every level, branch-only ancestors (`rjf`,
  `project`) rendered as heads, counts are whole-subtree rollups with the
  exact scope's own count in parens when smaller (`tech 296 (280)`). Each
  head collapses/expands via server-rendered `<details>` — expanded by
  default, keyboard-accessible, zero JS. Exact-scope names keep linking to
  `/scope/{name}`; branch heads are inert text. Unlike the CLI the page is
  never truncated. Presentation-only: the `/stats` page, every `/api/*`
  JSON shape, `/scope/{name}`, and storage are unchanged.

### Fixed
- **Nightly tagger window no longer reports a false failure.**
  `contrib/systemd/kengram-tagger-night.service` ran `kengram worker` (which
  never self-exits) under `RuntimeMaxSec=21600`, and systemd always records
  a RuntimeMaxSec-triggered stop as `failed (Result: timeout)` — so every
  window, including successful ones, showed `failed` each morning (observed
  3+ weeks live). `ExecStart` now ends the window itself via an inner
  `timeout --signal=INT` (the same graceful shutdown `KillSignal` maps to),
  normalizing the expected time-reached sentinel to exit 0; `RuntimeMaxSec`
  stays as the outer safety net and genuine failures still redden the unit.
  Docs walkthrough updated.

## [0.4.0] — 2026-11-08

Thought rescoping (M7.2): supervised re-filing of existing thoughts under a new
scope, with an append-only audit trail. Amends the immutability contract
(DESIGN.md §10): `scope` is operational metadata, mutable **only** through the
rescope paths — `content`, `source`, and `created_at` stay immutable.

### Added
- **Thought rescoping (M7.2).** `rescope_thought` MCP tool + `kengram rescope`
  CLI re-file a thought under a new scope; update, audit, and tag-job requeue
  commit in one transaction (locking pre-read; PG16-safe audit). The tool
  requires a one-sentence `reason` and takes an optional free-text `actor`;
  it is idempotent (already at target → `changed: false`), with unknown ids a
  clean error distinct from the no-op. The CLI adds **subtree renames**
  (`--scope <old> --to <new>` — dotted-boundary: `work.foobar` is never
  touched by `work → …`; CLI-only, taxonomy maintenance is an operator
  workflow) and `--dry-run` on both forms, which runs the identical guards and
  plan, prints accurate match + requeue counts, and commits nothing.
- **`scope_changes` audit table (migration `0012`).** Append-only: every move
  records `old_scope` (the pre-update value per row), `new_scope`, `actor`,
  `reason`, `changed_at`. Full history stays SQL-only. Guards shared by CLI
  and MCP — required non-blank reason, target validation, empty-dotted-segment
  rejection (`work.`, `work..x`, `.work`), self-nesting rejection
  (`work → work.archive`) — enforced again inside the storage write engine as
  defense-in-depth.
- **Re-tagging on move.** Rescoped live thoughts re-enqueue their tag job
  (retracted rows and an unconfigured `[tagger]` do not), so tags re-derive
  under the new scope's controlled vocabulary.
- **Last-rescope hint.** `get_thought` / `/api/thoughts/{id}` / web
  thought-detail surface `rescoped_at` + `previous_scope` (the latest
  `scope_changes` hop), mirroring how retraction state renders.

### Changed
- **Contract:** `thoughts.scope` reclassified from claim content to operational
  metadata (DESIGN.md §10 amendment, 2026-11-06). Ad-hoc `UPDATE … SET scope`
  remains forbidden; the sanctioned write paths are the rescope CLI/tool, and
  they keep the audit trail.

## [0.3.0] — 2026-06-30

Read-only web UI (M8) over the existing corpus, plus two retrieval-core fixes.

### Added
- **Read-only web read surface (M8).** A human-facing browser UI served by the
  `kengram` binary, gated behind `[web].enabled` (default false): full-text/hybrid
  search, thought-detail with provenance, an interactive link-graph visualization
  (cytoscape), and a scope browser. Rust SSR (askama) + vanilla JS — no Node/TS
  toolchain. Five read-only `/api/*` endpoints reuse the same `kengram-mcp`
  orchestrators as the MCP tools and serialize through their canonical mappers, so
  `/api/*` JSON is byte-identical to `/mcp`. A Host-header guard mirrors the rmcp
  `allowed_hosts` boundary. No write/mutation routes; `psql` remains the
  write/admin interface and `/mcp` the agent interface. This reverses the v0.1.0
  "no web UI" non-goal.
- **Hierarchical scope search.** A trailing dot (`rjf.`) searches the whole scope
  subtree (`scope_prefix`); an exact scope (`rjf.tech`) stays an exact match.
- **Relevance floor (web).** A Focused/Balanced/Broad selector drops the weak
  vector-kNN tail the cross-encoder scored below a `min_score` floor; no-op when
  the reranker didn't run, so an embedder outage never blanks the page.

### Fixed
- **`search_thoughts` honors `limit > 32`.** The per-leg fetch and rerank
  `candidate_pool` now scale to the requested `limit` instead of being silently
  capped at the default-32 pool. Benefits MCP agents too; no wire-shape change.
- **Reranker chunks oversized batches.** `TeiReranker` now splits rerank batches
  to `[reranker].max_batch` (default 32 = TEI `--max-client-batch-size`) and merges
  with offset, fixing the HTTP-422 that the `limit` fix exposed.

## [0.2.0] — 2026-06-15

### Added
- **Tagger-quality eval harness (M7.1).** A golden-corpus evaluation harness that
  scores tagger output (precision/recall over people/entities/topics/kind) directly
  from the database, with a cross-model sweep (`tagger-sweep.sh`) and a dedicated
  eval-harness reference doc. Plus M7.1.1 unattended-run hardening for long sweeps.

## [0.1.0] — 2026-06-03

Initial public release. A self-hosted, MCP-native memory service: it stores agent
thoughts in Postgres + pgvector and exposes them to any MCP-capable client.

### Added
- **Capture & hybrid search (M1).** Immutable `thoughts` store; retrieval fuses
  vector kNN (BGE-M3) and trigram lexical search via reciprocal rank fusion with a
  recency boost. Four MCP tools: `capture`, `search_thoughts`, `recent_thoughts`,
  `list_scopes`.
- **Async embedding pipeline.** `pending_embeddings` queue drained by a worker;
  pluggable embedder backend (Ollama / TEI / any OpenAI-compatible `/v1`).
- **Cross-encoder reranking (M3).** Optional TEI reranker stage with an A/B
  benchmark harness (nDCG@10 / MRR); silently degrades if unavailable.
- **Tagging sidecar (M4 / M4.1).** JSONB tags (people, entities, topics,
  action_items, dates_mentioned, kind) written per thought; advisory, do not gate
  retrieval. Scope-aware controlled-vocabulary hinting. Content-fingerprint
  (SHA-256) dedup makes `capture` idempotent.
- **Relations graph (M5 / M5.2).** Thought-to-thought and polymorphic
  (entity / person / URL) links over a seven-relation closed vocabulary
  (`replaces`, `requires`, `references`, `supports`, `belongs_to`, `decided_by`,
  `refines`); soft-delete with audit. MCP tools `link_thoughts`,
  `unlink_thoughts`, `get_related_thoughts`, `get_thought`, `retract_thought`.
- **Stats CLI + tagger-extracted relations (M6 / M6.1).** `kengram stats` corpus
  and storage telemetry; the tagger auto-emits non-thought relations with
  `source='tagger'`.
- **Backup & restore (M7.0).** `kengram backup` / `kengram restore` with a
  manifest sidecar that validates schema head and warns on embedder/tagger drift.
- **Operator tooling.** Layered TOML + env config (`config/kengram.example.toml`),
  numbered sqlx migrations with a `migration_audit` table, and the
  `kengram serve` / `worker` / `migrate` / `embed-backfill` / `tag` / `bench` /
  `audit migrations` subcommands.

### Known limitations
- Single-user, single-session by design. No multi-tenant support and no web UI.
- No application-level auth yet (Tier 2 bearer tokens are planned). Default
  deployment is localhost-only (Tier 0).
- No Prometheus metrics or eval suite yet (remaining M7 scope).
- Tagger output quality varies by base model; tags are advisory only.

[Unreleased]: https://github.com/muckers/kEngram/compare/v0.6.1...HEAD
[0.6.1]: https://github.com/muckers/kEngram/compare/v0.6.0...v0.6.1
[0.6.0]: https://github.com/muckers/kEngram/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/muckers/kEngram/compare/v0.4.1...v0.5.0
[0.4.1]: https://github.com/muckers/kEngram/compare/v0.4.0...v0.4.1
[0.4.0]: https://github.com/muckers/kEngram/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/muckers/kEngram/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/muckers/kEngram/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/muckers/kEngram/releases/tag/v0.1.0
