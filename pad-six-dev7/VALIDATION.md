# DEV7 evidence and acceptance checklist

Built with DEV6 (4d70e32) as the feature baseline and the DEV5 worker and checkpoint changes. This is a private development package. All remote systems in these checks were simulated. The delivered pages can save real configuration after approval.

## Original DEV7 evidence

These results predate the guard repair. The current build has 544 actions. See [the browser guard notes](BROWSER_GUARD.md) for the new tests and limitations.

| Gate | Result |
|---|---|
| Embedded runtime | 14 files restored byte for byte in 10 staging calls. A conflicting file blocked setup. |
| Classic PAD text | Six pages, 533 statically counted actions and 14 inline script blocks. Quoting, references, payload and block checks passed. Native paste is pending. |
| JavaScript regression | 519 passed, zero failed. The separate ownership, boundary and local bulk suite passed 10 checks. The suites overlap. |
| Generated browser transport | 20 simulated scenarios, including lost responses, rate limits, identity drift, conflicts and duplicate reruns. |
| PowerShell | 20 configuration, 8 inventory, 12 authentication and transport, 4 worker, 66 bulk, 10 workbook, 9 ownership and 20 application field and offer checks passed. Additional segment, template and selector tests passed. |
| Recovery | 10 rejection and uncertainty cases plus 2 UTF-8 JSON Patch checks. A bulk 429 with a server wait blocked a replacement batch and a single editor save for the same company after cancellation. |
| Local integration | Localhost selector, deferred XLSX import, generated engine, checkpoint, report and dashboard. Tested with and without a resident worker. Chrome and tenant responses simulated. |
| Core workflows | Five modules each went through Analyze, Create, repeat Create, Update and repeat Update. Repeat operations sent zero additional writes in the fixture. |
| Dependent set refresh | Two verified edits and four existing inactive sets with 80 total assignments. Tested second approval, refusal, changed set ID, original workbook hash binding and combined reporting. The test uses real XLSX parsing and simulated responses and dialog choices. |

See `results/offline.log`, `results/regression.tap`, `results/pages.json`, `results/acceptance.json` and `results/performance.log`. The JavaScript transport suite retains its older two-run Update scenario for comparison. The new same-run test is `tests/followup.cjs` with `tests/followup.ps1`. The workbooks under `tests/data` are internal fixtures. Use the separate `samples` folder for a controlled DEV trial.

## Speed and remaining work

The normal synthetic Create case recorded 16 engine cycles, 8 dispatch calls, 34 simulated requests and 6 writes for two questions and four sets. DEV6 records the same request count. DEV7 targets local overhead and repeated work. The following measurements isolate local computation and process startup. They exclude real Chrome, native PAD and network latency.

```text
1.5.1-dev6 median ms per four sets 2.79 library 1002 assignments 80
1.5.1-dev7 median ms per four sets 1.23 library 1002 assignments 80
8 warm packet builds. Separate processes 5.53s. One worker 1.51s including startup and 100ms polling.
```

The comparison script checks identical assignment output before measuring repeated assembly. For a local comparison, pass the previous source path to `node tests/performance5.cjs`. To compare separate processes with the worker run `python tests/worker-benchmark.py`. Neither result predicts wall time on your laptop. The worker does not remove all PAD actions.

## Reproduction and limits

The development run used Linux, PowerShell 7.4.22, Node 24.24.0 and Python 3.12. Windows DPAPI was unavailable. The 10 Access Group and template journeys used a temporary test copy and an in-memory synthetic credential. The shipped runtime retains Windows credential protection. Real Windows dialogs, PowerShell 5.1, Windows DPAPI, Chrome attachment, six-tab PAD paste and an authenticated DEV run still need acceptance. The tests do not establish production readiness. See START_HERE.md for the operation matrix and limitations.

Run in the extracted folder in a permitted developer environment. Installing the test dependency needs access to npm. The subsequent test runner uses temporary run folders and localhost. No tenant credentials are needed.

```powershell
npm install --ignore-scripts --no-audit --no-fund
$env:SR_TEST_PWSH = (Get-Command powershell.exe).Source
python tests/offline.py
```

On Linux use pwsh on PATH. On Windows substitute pwsh.exe to compare PowerShell 7. The runner stops on the first failing suite. If a policy bars scripts, use your organization’s approved testing environment. For source changes, run `python build/build.py` before the tests and replace all six pages together. Regenerating the paired samples with `python build/samples.py` requires openpyxl.

## Windows DEV acceptance

1. Test all six tabs together. Confirm the version and empty error list. Record cold and warm setup separately.
2. Test the two sample workbooks in order using a new disposable name. Confirm approval rejection causes no save. Record the created ID and require the same ID on Update.
3. Confirm the existing four sets by ID before selecting Update. Compare each expected assignment, branching rule and inactive status. Decline incomplete previews. Never recreate the existing sets to test speed.
4. Record run ID, counts, error codes and elapsed time excluding approval. For interrupted writes, inspect the target and checkpoint before recovery. Never manually repeat an uncertain save.

5. Exercise a combined Update on disposable records only. Confirm the original set IDs, eligibility and separate second review. Decline the second review and check that verified question changes remain in the report. Never assume a cancellation reverses previous writes.
6. Compare the before and after run folders using timing.html, performance.json, journal.jsonl and report.json. Keep credentials and business content private. Check every record even when the run says finished.
