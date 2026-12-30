# The First Pour: architecture
The reader and founder dashboard currently have separate hosted previews. The reader source template preserves the branded accordion UX; the founder app is a practice UI with browser-local synthetic drafts and releases, not a live database client. Assets and editorial issue contents are intentionally omitted from this public repository.

## Data
Postgres/Supabase staging has an editorial schema with editions, immutable revisions, citation snapshots, source registry, founders, approvals, releases, and job logs. An edition is keyed by Eastern calendar date. Exact-revision approval precedes release; subsequent corrections create new immutable releases. Every released edition is retained. Draft and log cleanup (proposed 90 days) and rolling backups (target 30 days) are not scheduled.

## Security
All editorial tables have RLS enabled with no broad policies or direct browser grants. The authenticated role has schema usage solely for a narrowly scoped founder overview function; the internal security-definer implementation validates the signed-in user, verified email, enabled founder record, and session identifier. Anonymous execution is denied. No founder is enrolled at the time of writing, and positive authentication testing is pending. The public RPC wrapper is security invoker and read-only. Writes must be separate authenticated server actions, verified actor identity and future MFA policy; do not expose a generic SQL endpoint or service-role credential.

## Run and verify
Serve apps/reader with a static HTTP server; serve apps/founder/dist separately. They use no external libraries. Run node apps/founder/test-model.mjs for the practice state machine. Install jsonschema in a local virtual environment and run python -m unittest discover -s contracts for the JSON contract. Run database migrations in chronological order ONLY on a dedicated empty staging instance. Use the rollback-only SQL tests after applying migrations. Do not run migration files again on a database that already recorded them. Source onboarding data is managed separately. Auth onboarding requires an explicitly authorized founder account.

## Delivery
develop is the integration branch. main stays stable; no automatic deployment is configured. Do not commit secrets, account IDs, live endpoint configuration, private issues, contact lists, data exports, or host manifests. Actual operational data remains in Supabase or private project storage.
