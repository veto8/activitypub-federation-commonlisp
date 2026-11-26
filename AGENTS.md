# AGENTS.md — activitypub-federation-commonlisp

## What this is
A Common Lisp port of the `local_federation` demo from `../activitypub-federation-rust`. It runs two ActivityPub instances in one SBCL process and exercises WebFinger, signed inbox POSTs, Follow/Accept and Create/Note delivery. This is a runnable demo, not a port of the full Rust crate API.

## Stack
- SBCL with Quicklisp and ASDF
- Hunchentoot custom acceptor for per-instance routing
- Dexador for outbound HTTP, QURI for URL handling
- cl-json for ActivityStreams JSON, Babel for UTF-8
- Ironclad for RSA-SHA256 HTTP Signatures, local DER/PEM parsing for inbound public keys
- local-time for Date headers, Bordeaux threads for store locks
- AGPL-3.0, matching the crate being ported

## Structure
- `activitypub-federation-commonlisp.asd` — system definition and dependency list
- `main.lisp` — Quicklisp loader and launcher (`--keep-running`, `--data-dir` supported)
- `src/package.lisp` — package, condition and `fail` helper
- `src/util.lisp` — JSON, Base64, SHA-256, URL, query and date helpers
- `src/crypto.lisp` — RSA key generation, DER/PEM encoding, signing and verification
- `src/model.lisp` — node, user and post structures with locks
- `src/storage.lisp` — memory/file/sqlite stores, dedupe seen-set, dead letters, node snapshot persistence
- `src/queue.lisp` — durable delivery queue with retry backoff, dead-letter recording, configurable workers
- `src/federation.lisp` — WebFinger, activity builders, delivery and inbox verification
- `src/server.lisp` — Hunchentoot acceptor and HTTP routes
- `src/demo.lisp` — two-instance scenario and `main`
- `ask.sh` / `ask.d/` — task runner (setup, run, clean)
- `README.md` — scope, requirements and commands; logo is the first line
- `activitypub-federation-commonlisp.svg` — README logo

## Run
The user runs all Lisp commands; do not compile, test or run Lisp code in the agent environment.

```sh
./ask.sh
sbcl --script main.lisp
sbcl --script main.lisp -- --keep-running
sbcl --script main.lisp -- --data-dir ./data
```

Task 1 installs Quicklisp and registers the checkout in `~/quicklisp/local-projects`; task 2 runs the demo.

## Patterns
- The Rust split is kept: protocol mechanics in `src/federation.lisp`, HTTP wiring in `src/server.lisp`, application data and demo flow in `src/model.lisp` and `src/demo.lisp`.
- Default demo runs in-memory; `--data-dir` enables SQLite-backed persistence. Storage/queue primitives provide DB/file persistence, inbox dedupe, retries, dead-letter recording/replay, and configurable workers.
- Signed header list is `(request-target) host digest date` with `hs2019` as the algorithm label.
- Inbox requests are verified by Digest and HTTP Signature before the activity is handled.
- Instances are `localhost:8001` (alpha) and `localhost:8002` (beta), bound to `127.0.0.1`.

## Conventions
- Keep the README logo as its first line.
- No comments in code unless asked.
- Preserve the application-vs-protocol split from the Rust example.
- Apply workspace permissions after edits: `chown -R 1000:33 <project>` and `chmod -R g+w <project>`.
