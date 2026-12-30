# Faster question and set runs

Decision for API4.3 at 9ad7725. Keep single-page paste, workbook rules, native PAD, local credentials and explicit approval. First remove redundant transport, then reduce redundant reads. No changes to live actions in this planning commit.

## What we can reproduce

Run `node single-main-api43/profile.cjs` at the repository root using Node 24. No tenant, browser login, network or credentials. This executes the JS runtime's tick and compact functions with the existing synthetic server in process. Each fixture has two new Custom Yes/No questions, four public sets with distinct country values and three shared references per set (two new and one existing). All eight fixtures reached six synthetic CREATED_VERIFIED outcomes. This exercise models the successful path. The photographed REVIEW_REQUIRED results are a different path.

| Existing questions | Text | Activate | Requests | Response chunks | Tick chunks | Projected compressed response chunks | Projected tick chunks without trace echo |
|---:|---|---|---:|---:|---:|---:|---:|
|50|Repeated pattern|No|38|40|10|0|2|
|50|Repeated pattern|Yes|54|48|26|0|2|
|50|Varied|No|38|45|28|0|2|
|50|Varied|Yes|54|57|72|0|2|
|1000|Repeated pattern|No|38|190|46|10|3|
|1000|Repeated pattern|Yes|54|318|118|18|3|
|1000|Varied|No|38|250|222|50|14|
|1000|Varied|Yes|54|426|602|90|14|

Chunk estimates use the 12,000-character cutoff. Zero means inline. Varied labels use deterministic 128-character synthetic strings to stress compression. Node gzip models browser compression. Projections exclude metadata, nonce overhead, uploads, script launch, network and disk time. No Windows speedup is claimed. The last column is a size experiment only. Never delete the recovery trace. An independent exact-reference microbenchmark resolved 4 × 20 references against 1,000 questions in 2–20 ms across four samples here. This excludes remote fetch, workbook parsing, fuzzy suggestions and UI waits.

### Request accounting

| Phase | Count | Reason |
|---|---:|---|
| Discovery | 4 | Question list, set summaries, organization fields and one value page |
| Questions | 6 | Two scoped duplicate lookups, writes and detail checks |
| Four drafts | 28 | Per set, duplicate list, organization fields, values, constraint list, question dependencies, create and detail |
| Optional activation | 16 | Per set, overlap list, question dependencies, activation and detail |

On the successful active path this is nine full question inventory reads and thirteen set list reads. Only one of each is initial discovery. Additional pages, existing matches, other question types and failures change counts. Replay of a prior trace entry does not issue another HTTP request. ReceiveIndex counts packet fragments. Neither quantity counts creations.

## Delivery sequence and gates

1. **Make stalls visible and reject invalid input early.** In windows.ps1, ReportEngine_ControlJson and the selector, publish phase, item, elapsed time, last request tag, cumulative bytes and chunks, and separate wait and compute timers. Use an allowlist of metric names and numeric counts. Never log credentials, URLs, tenant identifiers or question text in metrics. Surface RESOLVE in the current tab with a clear action and expiry. Show-SRResolution currently allows 15 minutes and the approval dialog also waits. Show worksheet, row, field, reason and affected sets before discovery for deterministic workbook errors. Never silently infer Custom. Preserve valid independent work. Report reviewed, pending, saved inactive, activated and independently verified separately.
2. **Reduce transport without changing decisions.** In DispatchRequest_DispatchPacketJson compress large raw JSON before Base64 when smaller. Keep small replies inline. Poll compression by transfer ID without dispatching again. In DispatchRequest_ControlJson limit decoded size and verify ID, codec, lengths and integrity. Reject corrupt and stale packets. For returning compact ticks, bind to the disk checkpoint via run, owner, phase, cursor, sequence and nonce. Under the checkpoint guard reconstruct the exact prior trace from disk for REQUEST, ERROR and OUTCOME, preserving write detection. Retain full context at approval and resolution. Next send only the new receipt to a matching cached browser frame. On cache loss restore checkpoint and context with identity checks. Never repeat a pending write. Gate on identical requests, plan fingerprints, review reasons, write intents and readbacks.
3. **Choose search by evidence.** Deduplicate references by scope and exact identity while retaining source rows. For questions alone retain the current AUTO limit of 25 safe titles as a ceiling pending timings. Use scoped search only with stable complete results and working scope checks. If ambiguous, paginated, stale or unsupported, fall back to full discovery before approval or require review. For sets use one initial inventory and index by ID, exact name and text with lists for collisions. Preserve inactive, archived, deleted and scope rules. Never authorize an automatic match from fuzzy suggestions. Querying names alone misses label references. Reuse verified new IDs immediately. No unverified public endpoint or new private route.
4. **Reduce duplicate reads at the same decision point.** In LibraryLookupEngine.execute use the fresh constraint list after organization validation for both duplicate and constraint checks on new sets. Recheck exact scoped identity, overlap and limits together. This saves four successful-path reads in this fixture. Keep fresh dependency validation before save and activation. Compare relevant IDs inside the authorized browser and return only complete validated evidence once equivalence is proven. If the service cannot prove freshness or completeness, keep the full read. Never treat a time-to-live as proof. Retain independent detail GETs. Historical evidence in pad-universal/docs/har-evidence-matrix.json shows set summaries omit assignments and a 422 can leave an inactive record. Reconcile before any retry.
5. **Roll out in isolation.** Use a versioned sibling runtime and one separate pasteable Main. Keep the current version for outstanding checkpoints. First compare Analyze plans and timing on identical inputs. Test lost browser context, changed tenant, expired approvals, incomplete pagination, ambiguous labels, changed dependencies, concurrent duplicate, inactive 422, timeout after save and crash before receipt. Require zero duplicate saves, identical decisions and no writes in Analyze. For authorized DEV only, verify drafts before testing activation. Keep API and browser identities separate until their mapping is verified. Publish baseline and candidate median and worst times for at least five comparable runs, excluding separately reported user wait. Target at least 50% lower machine time on the slow fixture without weakening these checks. Revert to the original flow only for a fresh run after reconciliation.

## Interpreting a slow run

Use journal.jsonl locally. Compare RUN_STARTED, REQUEST_RECEIPT tags and time gaps, BATCH_APPROVED, WRITE_INTENT and outcomes. A long gap can include user wait. The previous run's BROWSER_GUARD failure cannot diagnose a different run. If the last event is an unresolved intent, reconcile in the original version. Do not press Save again. No raw logs are needed for benchmarking.
