<img src="activitypub-federation-commonlisp.svg" alt="ActivityPub Federation Common Lisp logo" width="120">

# ActivityPub Federation Common Lisp

A Common Lisp port of the `local_federation` example from
[`activitypub-federation-rust`](../activitypub-federation-rust). It runs two ActivityPub
instances in one SBCL process and demonstrates the federation loop end to end.

## What is ported

- Two local instances on `localhost:8001` and `localhost:8002`
- WebFinger discovery and actor JSON with `@context`
- In-memory users, posts and followers
- Signed inbox POSTs using RSA-SHA256 HTTP Signatures, Digest, Host and Date headers
- Follow and Accept delivery
- Create/Note delivery to followers
- Actor dereferencing for signature verification
- Hunchentoot routes as the web-server adapter

## Production plumbing (initial increment)

- Pluggable store interface: `memory-store` and `file-store`
- Inbox deduplication by activity `id` via store seen-set
- Delivery queue with retry backoff and dead-letter recording (`src/queue.lisp`)
- Node snapshot persistence/load hooks for file-backed stores

## Still not ported

- The full Rust crate API, traits and generic fetch/collection helpers
- actix-web support
- Database-backed persistence, distributed queue workers, SSRF hardening and full production hardening

This keeps the same split as the Rust project: protocol mechanics in `src/federation.lisp`,
HTTP wiring in `src/server.lisp`, and application data plus the demo scenario in
`src/model.lisp` and `src/demo.lisp`.

## Requirements

- SBCL
- Quicklisp
- Quicklisp libraries: Hunchentoot, Dexador, QURI, cl-json, cl-base64, Ironclad,
  local-time, Babel and Bordeaux threads

## Run

```sh
./ask.sh
```

Run task 1 to install Quicklisp and register the checkout, then task 2 to start the demo.

Direct source run:

```sh
sbcl --script main.lisp
```

To keep both HTTP servers running after the scenario:

```sh
sbcl --script main.lisp -- --keep-running
```

The demo prints the follow exchange, then the post received by alpha, then stops the
servers unless `--keep-running` is passed.

## Layout

- `activitypub-federation-commonlisp.asd` — ASDF system definition
- `main.lisp` — Quicklisp loader and launcher
- `src/util.lisp` — JSON, Base64, URL and date helpers
- `src/crypto.lisp` — RSA keys, PEM/DER encoding, signing and verification
- `src/model.lisp` — in-memory node, user and post structures
- `src/federation.lisp` — WebFinger, activity building, delivery and inbox verification
- `src/server.lisp` — Hunchentoot acceptor and HTTP routes
- `src/demo.lisp` — two-instance scenario
- `ask.sh` / `ask.d/` — task runner
- `AGENTS.md` — agent notes

## License

AGPL-3.0, matching the crate this demo was ported from.
