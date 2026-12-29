# API4 validation results — 29 December 2026
Source baseline: API3 GitHub commit 83dbafb8456155f26fa812e98cb07e648df0bfc7. Candidate v1.4.2-api4 is local, not committed or pushed.

| Check | Passed |
|---|---:|
| Node/jsdom including five additional question-identity checks, UI and real localhost bootstrap | 513 |
| Bounded transport | 7 |
| PAD structure | 8 |
| Inventory safeguards | 8 |
| Existing configuration operations | 20 |
| Bulk engine (34 ordinary checks plus one stress check) | 35 |
| Native runspace mock transport assertions | 4 |
| Total distinct counted checks | 595 |

The final normal suite passed on Linux with PowerShell 7.4.6. Runtime/source/embedded-ZIP/page pins all match. A disposable synthetic .xlsx passed the actual embedded PowerShell exact-sheet reader and bulk header parser (three expected data rows, parent retained). No vendor requests, live credentials or real tenant writes.

## Stress evidence
A run of tests/bulk.ps1 with SR_BULK_STRESS=1 completed 1,000 synthetic department writes using the real plan, durable checkpoint, drift checks, dependency scheduling, and mock transport/readback. Exactly 1,000 verified; maximum wave size 3; elapsed 298.55 seconds on this host. The same suite tested 1,000-row read-only preview in 3,410 ms with two mock GETs and zero writes (final normal rerun: 2,783 ms). The mocked send does not measure network concurrency; tests/bulk-workers.ps1 separately verified the real native runspace pool overlaps three local stub calls, preserves order and enforces the wave bound. The stress run predates a final defensive copy of deferred requests (not exercised by its department-only workload); the final normal suite, including deferred field/value dependencies, passed after that change. No end-to-end SmartRecruiters performance claim.

## Run independently
From pad-universal in a development environment (runtime operators do not need Node):
- Install development jsdom 26.1.0 using npm, have PowerShell on PATH or SR_TEST_PWSH set.
- npm test
- node --test native-action-match/bounded-transport/test_transport.cjs
- cd native-action-match/bounded-transport; python test_pages.py (then return to pad-universal)
- pwsh -NoProfile -File tests/inventory.ps1
- pwsh -NoProfile -File tests/configuration.ps1
- pwsh -NoProfile -File tests/bulk.ps1
- pwsh -NoProfile -File tests/bulk-workers.ps1
- Set SR_BULK_STRESS=1 before running tests/bulk.ps1 to include 1,000 mock writes. Expect several minutes.
- python tests/api4-integrity.py
- python build_api4.py to rebuild after source changes, then verify integrity and re-run tests.

## Pending
Real classic PAD import, Windows PowerShell 5.1, authorized DEV API authentication/permissions/rate-limit/latency, live API mutations, actual Windows recovery and concurrent multi-device coordination. Do not use production. The current batch implementation favors conservative verification and checkpointing over maximum throughput; further checkpoint/report delta optimization is desirable.
