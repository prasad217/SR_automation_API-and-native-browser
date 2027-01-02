# API 4.4 · Offline acceptance

The six files are generated from the pinned API 4.3 fast2 source with the performance changes in this directory. The predecessor is `pad-six` at revision `924594f6c2b99f8029e6fafca2e09de534afacfe`. All measurements below use synthetic data and local execution on macOS with Node 18 and PowerShell 7.4.6. Windows PowerShell 5.1, DPAPI, native PAD import, browser extension timing and live tenant acceptance remain outstanding.

## Comparison on the same fixture

Four inactive sets reference an existing question in a library of 1,000 records. One organization criterion is selected. The simulation runs the generated JavaScript and PowerShell transport with mock XHR, an isolated checkpoint directory and a simulated batch decision. The fallback uses the same release with browser read grouping unavailable.

| Measure | Individual reads | Grouped reads |
|---|---:|---:|
| Underlying requests | 28 | 28 |
| PAD browser dispatches | 28 | 13 |
| Planning cycles | 34 | 19 |
| Modelled warm PowerShell actions | 102 | 57 |
| Independently verified inactive sets | 4 | 4 |

The model counts four startup actions, two per cycle, one receipt action per dispatch and measured transfer chunks. It assumes the selector and approval complete normally. The action counts are projections, not elapsed time measurements. A browser dispatch can poll multiple times.

Read-ahead uses an isolated planner copy and accepts at most four consecutive allowed GETs. It stops at a write, verification, approval, error, unsupported route, missing capability or elapsed read budget. The regular planner replays the response history before authorizing the next write. The existing library refresh for each set remains. Filtering happens after retrieval. No bulk write parallelism was added to the browser path.

The planner sends a short call when its verified build is available in the tab. The success fixture reused that call in 18 of 19 cycles. A missing planner triggers context restoration and a new browser guard. The index retains ambiguous names and labels. A verified question replaces the indexed inventory array.

## Checks

- **516 Node tests and 199 PowerShell checks passed.** PowerShell coverage includes storage, inventory, authentication, configuration, worker limits, bulk workbooks, reporting, ownership and usability. The 1,000-row bulk preview used two mock GETs and no writes.
- Six clipboard files under 60,000 bytes, ASCII compatible with CRLF, no BOM. Page calls, literals, loops, SHA-256 manifests and 702 expanded logical lines checked. LF conversion and a missing final newline were tested. Isolated setup reconstructed 26 parts and all 14 files. Cold, warm, duplicate, out-of-order and damaged-file checks passed.
- Ten missing or swapped helper cases and nine simulated PAD paths passed. These use a control-flow interpreter and cannot certify Windows Designer clipboard compatibility.
- Thirteen integrated transport scenarios passed, including changes to a question, missing or duplicate dependency, authentication failure, throttling, interrupted save, mismatched readback, browser reload, name collision, unavailable organization value, persisted inactive 422 and fallback. The harness also rejected a bad nonce, corrupt digest and duplicate receipt.
- Thirteen malformed grouped receipts and three interrupted-run recovery checks passed. The lost-response test recorded one write attempt and a halt for reconciliation.
- A separate engine fixture flagged two missing question categories before first dispatch. With valid Custom categories it verified two new questions and four inactive sets using the corresponding references. These tests use a mock question lookup and synthetic company data.

## Reproduce the release-specific tests

Run from this folder in a full repository checkout. Python 3, Node 18+ and pwsh are developer tools only.

```sh
python3 tools/build.py
python3 tools/check_pages.py
python3 tools/smoke.py
python3 tests/unpack.py
node tests/questions.cjs
node tests/transport.cjs
pwsh -NoProfile -File tests/recovery.ps1
```

The unpack test writes a disposable local scratch directory. The project-wide tests were run separately against a disposable copy of the repository fixtures using the extracted engine and runtime. No customer workbooks, tokens or run folders are included.

## Diagnostics

`FRAME_STATS` measures preparation, script characters, frame characters and upload chunks. `TRANSFER_STATS` records receipt handling time and compressed versus expanded size. `REQUEST_RECEIPT` includes browser polling duration and position for a browser group. Its duration includes time between PAD polls. `STAGE_TIME` separates workbook parsing, control work, reference resolution and approval waits. The batch approval timestamp is taken after the user answers.
