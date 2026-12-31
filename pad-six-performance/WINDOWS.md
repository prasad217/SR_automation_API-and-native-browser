# Windows test record for the six-page candidate

Use [these six pages](pages) together. Follow the [paste order](README.md) and use the [synthetic workbook](samples/API44_Sample_Workbook.xlsx). No additional installation is needed for the flow. The optional replacement from eba63f5 is incompatible with this build.

## Windows PowerShell 5.1 and PAD 2.75.00152.26342

Designer was reachable. An existing six-tab flow had 83 Main actions, 50 ms run delay, READY setup and a previous selector timeout. Those observations do not certify the new pages. The selector waits up to 20 minutes for a decision. An active WorkbookReader action during this interval can mean that Chrome is waiting for input.

| Isolated Windows measurement | Earlier setup | Candidate |
|---|---:|---:|
| Stage calls | 26 | 9 |
| PowerShell processes through verification | 28 | 11 |
| Cold setup | 112.82 s | 39.80 s |
| Warm inspection | 2.51 s | 3.71 s |

Each action used a separate powershell.exe process with a temporary LocalAppData directory. The clock excludes intentional failures and the selector. Single trials under varying load. PAD hosting and action delay can change these times. The ten-second cold target remains unmet. All 14 runtime files match the earlier build byte for byte. Staging concatenates at most three aligned fragments before each offset-checked write. The final archive and file digests remain mandatory.

The real loopback selector served HTML in 3.53 to 5.01 s from process start with Chrome launch replaced by a test URL receiver. Upload through checkpoint acceptance took 0.74 to 0.92 s. The selected question sheet alone appeared in the saved context. Cancellation, invalid workbook and bad session token checks passed. The parser read all eight sample records in 1.11 s, sets with prerequisite questions in 78 ms, and groups alone in 28 ms in the same process.

## Browser engine comparison

The original SR_Complete_config runtime at c70fdc3 and the current planner each processed two new questions and four dependent inactive sets against 1,000 synthetic questions. One Node trial without PAD, UI, network or grouping took 1.15 s and 46 cycles (38 requests) on the original and 0.79 s and 42 cycles (34 requests) on the current engine. Both verified all six records. These counts help explain why a small workbook can show over 40 cycles.

A separate four-set test used the same existing question, a Windows PowerShell bridge and mock XHR. Grouping already existed in eba63f5. The following comparison isolates grouping, not the startup change.

| Measure | Individual | Grouped |
|---|---:|---:|
| Plan to simulated approval from test start | 10.21 s | 4.43 s |
| End to end in harness | 28.12 s | 14.29 s |
| Cycles / dispatch groups / underlying requests | 34 / 28 / 28 | 19 / 13 / 28 |
| Browser steps including simulated polls | 172 | 107 |
| Planner, upload and dispatch script bytes | 2,510,054 | 1,760,270 |
| Base64 result bytes | 121,828 | 86,764 |
| Receive / upload chunks | 2 / 0 | 2 / 0 |
| Modeled warm PowerShell actions | 102 | 57 |

The harness uses one persistent PowerShell process per case and shorter polling intervals than PAD. Bytes omit poll wrappers, headers and extension overhead. Public API requests were zero. Two receive chunks did not dominate this fixture. Repeated inventory checks still occur before dependent writes to detect changed, ambiguous and removed questions. Removing those checks without an equivalent freshness guarantee risks stale assignments. The existing tenant check, batch approval, checkpoint and independent readback remain in place. Never retry an uncertain write manually.

All 13 mock transport cases passed. Reload now clears the planner inside the VM so the next cycle actually tests rehydration and tenant recheck. Recovery tests covered 13 invalid receipt groups and three interruptions. The page interpreter also passed 10 missing or swapped cases and nine flow scenarios.

## Coverage and limits

Access Groups use the public adapter. Screening Questions, Job-Specific Questions and Screening Question Sets retain browser create and update paths. Communication Templates retain restricted creation. Application Fields, Job-Specific Sets and Offer Templates remain review-only. Departments, Job Fields and Job Field Values retain separate public configuration controls. Availability depends on operation, permissions and validation. No credentials or live tenant were used. No live configuration changes were made.

The selector, decision dialogs and dashboard are still separate. Unified pause and resume, native Chrome timing, a full mixed-module DEV run, public API pagination performance and the reported 30-minute run remain unverified. Use Analyze first in an authorized test environment. No writes without explicit approval of the reviewed plan.

## Developer reproduction

From this directory in a full development checkout, with Python, Node and Windows PowerShell available, run the following. These commands are unnecessary for PAD deployment.

~~~powershell
$env:PWSH='powershell.exe'
$env:PYTHONUTF8='1'
python tools/check_pages.py --before
python tools/check_pages.py
python tools/smoke.py
python tests/unpack.py
python tests/selector.py
powershell -NoProfile -File tests/workbook.ps1
powershell -NoProfile -File tests/recovery.ps1
node tests/questions.cjs
node tests/transport.cjs
~~~

To compare the original engine, set PLANNER to the absolute path of its pad-universal/runtime/LibraryLookupEngine.js for the questions test only. Keep scratch, run folders, credentials and journals private.
