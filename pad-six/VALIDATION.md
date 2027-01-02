# Six-page validation

Source revision `c89d0aa77d00cfea3419da2a4858b093b921c2b5`, file `single-main-api43/sets-test/MAIN_SETS_TEST.txt`. Source SHA-256 with CRLF is `3ed330e31874d402c383f054addbb131fd192fa3fd45e1773d23efe4d48ddae2`. Page hashes are in [SHA256SUMS](SHA256SUMS).

## Paste format and setup

- Six ASCII-compatible UTF-8 files with CRLF, no BOM, one empty native control repository each. The largest page is 55,929 bytes. The input page is 256,991 bytes. Each PowerShell action uses the existing RunScript action with LocalScriptText and ScriptOutput mapped to PowershellOutput.
- Static tests validate the literal codec, balanced blocks, loop exits, subflow call targets and call order, page identifiers, LF and CRLF clipboard forms and final-newline removal. After expanding calls and removing setup routing and page checks, all 693 logical lines, including block delimiters, match the input in order.
- In an isolated local folder, PowerShell 7.4.6 ran the decoded setup scripts. All 25 embedded fragments assembled into the expected archive. All 14 file hashes matched. Warm reuse, stage cleanup and rejection of missing prior fragments, duplicate offsets and a damaged installed file passed.
- Ten empty or swapped helper scenarios and eight simulated control paths passed. The latter cover cold and warm runs, chunked upload and download, API-only routing, cancel, missing PowerShell output, browser target rejection and a bounded timeout. These tests stub the external actions.
- The isolated archive passed the existing transport checks and a synthetic four-set scenario with 1,000 existing questions, four verified inactive sets and 28 requests including discovery. The result applies to the test fixture only.

## Regression checks

The local project test suite ran on macOS with Node 18.18.2 and PowerShell 7.4.6. The JavaScript engine under test was taken from the sets-test runtime. Tests used mocks, fixtures and local services.

| Suite | Passed |
|---|---:|
| Node project tests | 516 |
| Checkpoint storage | 16 |
| Inventory and configuration | 28 |
| Authentication and worksheet checks | 12 |
| Worker concurrency | 4 |
| Bulk workbook and bulk operations | 77 |
| Functional report | 8 |
| PowerShell runtime and usability | 45 |
| Idle ownership | 9 |
| **Total before the separate page checks** | **715** |

No Windows PAD Designer, Windows PowerShell 5.1, DPAPI or live tenant acceptance was performed. The offline checks cannot certify clipboard import in a specific PAD build. They do not measure elapsed time on a Windows laptop. This packaging change retains existing limitations such as warnings for some unrecognized workbook tabs.

## Reproduce the page checks

From this directory in a repository checkout with Python 3, Node and pwsh on PATH, run:

```sh
python3 tools/build.py
python3 tools/check_pages.py
python3 tools/smoke.py
```

These developer checks use the existing project literal codec. They are not needed to paste the pages. The builder requires the pinned source. If the source changes, review the boundaries and update the source hash and page revision before rebuilding.
