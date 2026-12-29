# API4: bulk execution, safety and limitations

## Architecture
The API4 selector is part of the existing PAD flow. The local PowerShell bootstrap reads Excel, uses existing allowlisted public API transport and builds an in-memory plan. A server-issued preview ticket expires after ten minutes. No request is sent until the exact authenticated company is confirmed and the whole plan is explicitly approved. The preview defaults to read only. An immutable approval is scoped to that local session; after reconnect, a saved checkpoint must explicitly be re-authorized before any further send.

The new module is src/bulk.ps1. It reuses the API3 review/readback contract, with a verified company-scoped list cache per planning stage or wave. It orders ordinary departments/fields first, generated activation of a newly approved field next, then values. An existing inactive parent must have a separately reviewed explicit activation row. Deferred writes resolve fresh IDs from verified parent results, not from guessed names. Existing-name skips are not claimed as verified writes. Repeated/conflicting input targets and unsupported or missing data block approval.

The API4 identity fix also checks all matching question masters (including repeated identical rows) and forbids manual selection conflicting with all compatible master records. Genuine ambiguous matches still require resolution.

## Send, pause, recovery
- Default one request per wave. Operators may evaluate 2 or 3 independent requests in DEV, subject to authorized API limits. This is a conservative application setting, not a SmartRecruiters rate-limit specification.
- Before each wave, verify company, refresh needed inventories and compare against the reviewed plan. Persist all possible send intents in an atomic local checkpoint before any worker starts.
- Workers use the existing fixed HTTPS origin, method/path allowlist and local credential headers. Use a Windows PowerShell-compatible runspace pool. Workers do not retry writes.
- Checkpoint and verification: %LOCALAPPDATA%/SR_Universal/ConfigReviews/<company-id>.bulk.json. No credentials, tokens or raw vendor responses are stored there. Completed/cancelled checkpoints are archived on the next approved batch.
- The browser sends steps only after explicit approval. Close or pause between waves; the last in-flight wave may finish. Do not interrupt a write or replay its command. Reconnect and Load checkpoint, explicitly confirm prior execution stopped and authorize it. Continue only if state is APPROVED.
- HTTP 429 or other supported definite client rejections stop subsequent waves, with no automatic write retry. Correct the cause, safely cancel unsent rows, review reports and prepare a fresh batch for remaining records. HTTP 5xx, transport uncertainty or unreadable verification preserve HOLD. Reconcile read-only; if desired state cannot be verified, leave HOLD for operator review. Never manually delete an unresolved checkpoint.
- Local locking blocks simultaneous API4 normal-flow/bulk runs for the same company and the API4 record editor. Distributed locks and cross-version guarantees are not provided; avoid simultaneous automation or admin changes across machines/versions.
- JSON reports show source row, reviewed request, generated/deferred operations, state, HTTP status and verified ID without credentials. Treat configuration names and IDs as confidential.

## Scope
- Batch: department Create/Analyze, job field Create/rename/Activate/Analyze, values Create/rename/Analyze, hiring process Analyze. Access Groups retain their existing bulk workbook path. Question and set writes remain the existing browser engine.
- 1,000 workbook rows per batch. Additional generated activation rows are possible; report counts include them. No arbitrary dependency graph, deactivation/deletion, hiring process mutation, or bulk integration of all workbook modules.
- A parent reference uses verified unique ID/name or the name of a field created within that batch. A newly created parent supports Create values only. For existing inactive parents, use explicit activation; deferred update of an inactive parent's values is not supported. Split conflicting updates/activation of the same field into separate approved batches.
- The new panel reads a configurable tab and header row with recognized aliases. It does not automatically reinterpret arbitrary legacy layouts; use the supplied documented columns. Ordinary workbook workflow remains intact.
- Checkpoint replaces atomically before sends; not a guarantee against underlying filesystem or power-loss corruption. There is no mid-request pause or automatic uncertain-write retry. One active batch per tenant locally.
- Fresh inventories are intentionally read before and after bounded waves. The full checkpoint is rewritten each wave. Larger batches therefore have nontrivial local overhead. Any throughput improvement must be measured in authorized DEV; a synthetic concurrency estimate is not a live benchmark.
- Native Windows PAD paste/import, Windows PowerShell 5.1, live API payload/permissions/rate-limit behavior and data-management approval remain unverified. Do not run production writes.

## API4.1 changes
Filter the plan by row, record, ID or error. Needs attention shows invalid, rejected, blocked and uncertain rows. Clear both filters to approve the full plan. Filters do not limit execution. Intermediate waves return changed steps only. Pause or finish for the complete JSON export. The local listener renews its idle deadline after successful batch actions. Credential and preview expiry are independent.

Reauthorizing a checkpoint assigns a new owner under the company lock. The previous API4.1 console receives STALE_OWNER before any further dispatch, cancellation or reconciliation. Close it. This does not revoke an older application version or a process on another machine. Complete interrupted work in its original version before switching.
