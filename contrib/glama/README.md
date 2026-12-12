# Glama inspection recipe

[Glama's MCP directory](https://glama.ai/mcp/servers/muckers/kEngram) grades a
server's tools by building it in a container, launching it through
`mcp-proxy` (which wraps a stdio command), and reading what it lists. kEngram
needs Postgres to start, so `start.sh` brings up a throwaway Postgres +
pgvector inside the container, migrates it, and runs `kengram stdio`.

This is an inspection and trial setup, not a deployment: the database lives
in `/tmp` and disappears with the container, and there is no embedder or
tagger, so search runs trigram-only and nothing is tagged. Production runs
`kengram serve` (see `DEVELOPMENT.md`).

## Values for Glama's admin form (Admin → Dockerfile)

Glama generates the Dockerfile from these fields on a `debian:trixie-slim`
base, whose own repositories carry Postgres 17 and pgvector 0.8.

**Build steps**

```json
[
  "apt-get update && apt-get install -y --no-install-recommends build-essential postgresql-17 postgresql-17-pgvector && rm -rf /var/lib/apt/lists/*",
  "curl -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable && SQLX_OFFLINE=true /root/.cargo/bin/cargo build --release --locked -p kengram-cli && install -m 0755 target/release/kengram /usr/local/bin/kengram && rm -rf target /root/.cargo /root/.rustup"
]
```

The toolchain is installed, used, and deleted in one step on purpose: each
step becomes its own image layer, so deleting `/root/.rustup` in a later step
would hide it without shrinking the image. The binary needs only the system C
libraries at runtime.

**CMD arguments**

```json
["/app/contrib/glama/start.sh"]
```

**Placeholder parameters:** leave empty; kEngram needs no credentials to start.

**Diagnostic files**

```
/tmp/kengram-pg/postgres.log
```

Leave the base image, Node.js and Python versions at their defaults.

## Test it locally

Rebuild Glama's generated Dockerfile (copy it from the admin page), then:

```bash
docker build -t kengram-glama .
docker run -it --rm -p 127.0.0.1:8080:8080 -e MCP_PROXY_DEBUG=true kengram-glama
```

In another shell, list the tools through mcp-proxy's Streamable HTTP endpoint:

```bash
H=(-H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream')
SID=$(curl -s -D - -o /dev/null "${H[@]}" http://127.0.0.1:8080/mcp \
  -d '{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"local","version":"0"}}}' \
  | awk 'tolower($1)=="mcp-session-id:" {print $2}' | tr -d '\r')
curl -s -o /dev/null "${H[@]}" -H "Mcp-Session-Id: $SID" http://127.0.0.1:8080/mcp \
  -d '{"jsonrpc":"2.0","method":"notifications/initialized"}'
curl -s "${H[@]}" -H "Mcp-Session-Id: $SID" http://127.0.0.1:8080/mcp \
  -d '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'   # expect 10 tools
```

On a fast machine the image builds in about two and a half minutes and is
about 2.5 GB (mostly the Rust toolchain).

Without Docker, `start.sh` also runs on any Debian/Ubuntu host that has
`postgresql-<n>` and `postgresql-<n>-pgvector` installed and `kengram` on the
`PATH`.
