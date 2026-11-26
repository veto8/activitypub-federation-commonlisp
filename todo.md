# todo.md — activitypub-federation-commonlisp

## 2026-11-26 — production plumbing scope

**Status:** initial implementation landed in code; verification pending on host.

**In scope (initial pass):**
- Durable storage: SQLite-backed `sqlite-store` for users/posts/followers, inbox/outbox/activity records, seen-set dedupe, dead letters, private-key persistence/restore, node state restore on restart. Gaps: private keys persisted as plaintext PEM (no KMS/envelope encryption at rest), no DB migrations/schema versioning.
- Durable queue/workers: SQLite/file-backed job persistence, retry backoff schedule, dead-letter recording/replay helper, enqueue dedupe by job ID, configurable worker concurrency. Gaps: no admin/inspection API, at-least-once delivery (idempotent receive side via activity dedupe), no distributed workers.

**Deferred:**
- Inbox safety: stricter JSON/schema validation, content-type checks, body size limits, actor/object fetch verification, replay/timestamp policy.
- Security hardening: SSRF protections on fetches, redirect limits, DNS/IP checks, rate limiting, request timeouts, signature algorithm/key negotiation, key rotation.
- Protocol coverage: Undo/Delete/Update, collections/pagination, shared inbox, followers/following, object normalization, content sanitization, HTTP Signature variants compatibility (and/or LD signatures if needed).
- Operational concerns: structured logs/metrics/tracing, admin endpoints/tools, config/secrets management, migrations, backup/restore, test suite against real ActivityPub peers.

**Trigger:** pick up remaining in-scope gaps and deferred items after host compile/run verification.
