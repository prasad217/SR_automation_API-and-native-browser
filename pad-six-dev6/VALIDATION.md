# DEV6 validation and acceptance guide

This candidate is for controlled DEV testing. No live SmartRecruiters changes were made. The test harness uses local fixtures and simulated tenant responses. The six clipboard files contain real write paths.

## Evidence from this build

| Gate | Result |
|---|---|
| Embedded runtime | 14 files restored byte for byte in 9 staging calls. A conflicting file blocked setup. |
| Classic PAD text | Six pages and 468 statically counted actions. Quoting, references, payload and block checks passed. |
| JavaScript regression | 518 passed, zero skipped |
| Boundary, local bulk and worker ownership | 10 passed |
| JavaScript transport | 20 scenarios covering approval, creation, Update, rate limits, stale or missing records, conflicts and recovery |
| Selector | 15 module and operation combinations |
| Mixed Analyze | 11 scenarios including populated, empty, invalid and ambiguous input |
| Application fields and offer properties | 20 PowerShell checks across single-record and Excel bulk paths. A separate localhost selector run tested loading both inventories, company confirmation, single-select Create, same-ID Update, readback and duplicate suppression. |
| PowerShell | 20 configuration, 8 inventory, 16 authentication/transport/workbook, 4 worker, 63 bulk, 10 workbook ingestion and 9 owner cases passed. Separate template adapter checks passed. |
| Localhost integration | Real PowerShell selector, XLSX import, generated engine, checkpoint, report and dashboard. Simulated Chrome and tenant. Analyze completed at 100% with zero write intents. |
| Windows write simulations | 25 scenarios across five modules. Each module runs Analyze, Create, repeat Create, Update, repeat Update. The repeated operations produce zero additional saves. |
| Small XLSX examples | Missing Update held. Create verified, repeat Create recognized, Update verified, repeat Update recognized. |

See `results/acceptance.json` for the extended transport suite, `results/selector.log` for the extra tab checks, `results/app-selector.log` for the additional Windows selector integration test, `results/offline.log`, `results/regression.tap` and `results/pages.json`. Suites overlap. Counts should not be added together as unique business scenarios.

## Windows simulation boundaries

The localhost selector received a real XLSX for each case. Windows PowerShell produced the engine script, processed checkpoints and saved reports. Node executed the generated script against a persistent synthetic tenant. The tests substituted browser transport, the live DOM guard, public HTTP and the user approval dialog. They never contacted a tenant. Each successful Update had to preserve the ID from Create. The tests also check the set stays inactive, the required flag changes, group scope switches, and the template subject changes.

The separate selector test executes the exact JavaScript probe from Main. The run URL passes. Another run, a different fragment, a SmartRecruiters URL and missing selector controls fail. Native PAD action parsing, Chrome extension communication, actual page selectors and tenant permissions still require live acceptance.

## What changed for your workbook

The selector checks the requested connection and company before parsing workbook XML. It stages the uploaded file and validates its hash. Browser workflows check the target before parsing. A failed connection, unreadable workbook or invalid target can still stop the entire run. For a readable file, each selected module gets a separate row assessment. Missing Question Category in two required master rows held those rows plus four dependent sets in the test. No business inventory reads or choices were required in that simulation. Correct a custom question to Custom only when that is its actual category.

The planner shares a run-scoped question inventory. Equivalent ambiguous assignments share a choice across sets. Identity, candidates or context changes can trigger another decision. Pre-save and activation checks refresh critical dependencies. Each eligible browser group can collect up to 12 compatible GETs, stopping on an error. It does not batch writes or run every request in parallel. Analyze reports planned and held work separately from verified changes.

| Synthetic scenario | Engine cycles | Requests | Writes | Result |
|---|---:|---:|---:|---|
| DEV6 invalid questions with valid job question and template | 2 | 7 | 0 | 2 ready, 2 invalid questions, 4 dependent sets held |
| DEV6 preview with two extra empty module selections | 1 | 4 | 0 | 6 ready |
| DEV6 populated questions, job-specific questions, sets and templates | 1 | 9 | 0 | 8 ready |
| DEV6 two questions and four inactive sets | 16 | 34 | 6 | 6 verified |
| DEV6 four inactive sets only | 10 | 28 | 4 | 4 verified |

Counts exclude setup, connection probes, workbook parsing and user review. In the six-create case the four sets each had 20 assignments and matched the fixture. In the mixed Update test, two question edits were verified and four dependent sets were held with ASSIGNMENT_ID_MISMATCH. The updateRecheck test submitted the same workbook again against the changed fixture. The second plan recognized both questions as existing matches, updated only the four sets and preserved every record ID and the 80 assignment links. All four sets stayed inactive. Apply wording edits first and re-preview the sets. A dropped response left an uncertain result without automatic write replay. No Windows or live duration is inferred from cycle counts.

## Application field validation

The single-record test uses the real HTTP routing and request serialization functions. A simulated web request function checks the URI, JSON shape and UTF-8 bytes. The bulk test sends each reviewed operation through that same simulation. Worker concurrency has separate tests. The new tests cover a two-page inventory, opaque page tokens, repeated tokens, company drift, type changes, duplicate names, external code preservation, response loss, reconciliation, Excel import, unchanged IDs and repeated approvals.

The additional selector test loads the actual localhost HTML into jsdom and drives the Windows workflow with a synthetic API key. It replaces the remote web request function. Its output is recorded separately in results/app-selector.log. It does not establish live write permission or native Chrome connectivity.

## API evidence and limits

- SmartRecruiters documents [candidate property definitions](https://developers.smartrecruiters.com/reference/configurationcandidate-propertiesall-1), [paginated values](https://developers.smartrecruiters.com/reference/configurationcandidate-propertiesvalueslist), [creating values](https://developers.smartrecruiters.com/reference/configurationcandidate-propertiesvaluescreate-1) and [updating labels](https://developers.smartrecruiters.com/reference/configurationcandidate-propertiesvaluesupdate-1). The field ID and option ID identify different objects. DEV6 uses the V2 list for selection fields and the configuration endpoints for single-select writes and item readback.
- [Offer properties](https://developers.smartrecruiters.com/reference/configurationoffer-propertiesall-1) are grouped by category. Their keys identify fields used in offers. A document template needs its own editor and verification.

- [Message Templates V2 GET](https://developers.smartrecruiters.com/reference/getmessagetemplatesv2) and [PUT](https://developers.smartrecruiters.com/reference/updatemessagetemplatev2) document the new email path. The retrieved PUT specification names the operation and response but omits an explicit request body. The proposed template and criteria envelope is an implementation assumption. Test against a disposable generic email with the same company, criteria, default locale and channel. The first version edits subject and body only. The adapter requires plan approval, a fresh baseline and an independent same-ID list read after saving. Empty or ambiguous data can block it. It does not send email.
- [Departments list](https://developers.smartrecruiters.com/reference/configurationdepartmentall-1) and [create](https://developers.smartrecruiters.com/reference/configurationdepartmentcreate-1) support inventory and creation. [Hiring process list](https://developers.smartrecruiters.com/reference/configurationhiring-processall-1) and [detail](https://developers.smartrecruiters.com/reference/configurationhiring-processget-1) support retrieval. No verified department edit or hiring process configuration write route was established.
- Job-specific sets, application field definitions and offer template administration still require verified write and readback contracts. The browser question and set workflows depend on the tenant's current web interface and permissions.

## Repeat the offline checks

Production use of the PAD flow does not require Python or Node. For developer tests use Python 3.11 or newer, Node 22 or newer, jsdom 26.1.0 and PowerShell. This run used Windows PowerShell 5.1.26100.9168, Python 3.12.7, Node 22.9.0 and jsdom 26.1.0. The tests used Windows DPAPI with synthetic credentials and local loopback sockets. The measured isolated setup was 6.02 seconds cold and 0.42 seconds warm. These numbers exclude PAD and SmartRecruiters.

Run in the extracted folder in a permitted developer environment. Installing the test dependency needs access to npm. The subsequent test runner uses temporary run folders and localhost. No tenant credentials are needed.

```powershell
npm install --ignore-scripts --no-audit --no-fund
$env:SR_TEST_PWSH = (Get-Command powershell.exe).Source
python tests/offline.py
```

On Linux use pwsh on PATH. On Windows substitute pwsh.exe to compare PowerShell 7. The runner stops on the first failing suite. If a policy bars scripts, use your organization’s approved testing environment. For source changes, run `python build/build.py` before the tests and replace all six pages together. Only regenerating the twelve paired sample files with `python build/samples.py` requires openpyxl.

## Windows DEV acceptance

1. Test all six tabs together. Confirm the version and empty error list. Record cold and warm setup separately.
2. Test the two sample workbooks in order using a new disposable name. Confirm approval rejection causes no save. Record the created ID and require the same ID on Update.
3. Confirm the existing four sets by ID before selecting Update. Compare each expected assignment, branching rule and inactive status. Decline incomplete previews. Never recreate the existing sets to test speed.
4. Record run ID, counts, error codes and elapsed time excluding approval. For interrupted writes, inspect the target and checkpoint before recovery. Never manually repeat an uncertain save.
