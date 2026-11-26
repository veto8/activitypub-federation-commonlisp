# todo.md — activitypub-federation-commonlisp

## 2026-11-26 — production plumbing scope

**Status:** agreed, not started (beyond initial in-memory/file primitives already landed).

**In scope next:**
- Durable storage: DB-backed actors/objects/activities/followers/inbox-outbox state; persist private keys securely; restore node state on restart.
- Durable queue/workers: persistent job queue, retry schedule, dead-letter inspection/replay, idempotent workers, concurrency controls.

**Deferred:**
- Inbox safety: durable activity-ID dedupe, stricter JSON/schema validation, content-type checks, body size limits, actor/object fetch verification, replay/timestamp policy.
- Security hardening: SSRF protections on fetches, redirect limits, DNS/IP checks, rate limiting, request timeouts, signature algorithm/key negotiation, key rotation.
- Protocol coverage: Undo/Delete/Update, collections/pagination, shared inbox, followers/following, object normalization, content sanitization, HTTP Signature variants compatibility (and/or LD signatures if needed).
- Operational concerns: structured logs/metrics/tracing, admin endpoints/tools, config/secrets management, migrations, backup/restore, test suite against real ActivityPub peers.

**Trigger:** pick up deferred items after the two in-scope production-plumbing items are implemented and verified.
