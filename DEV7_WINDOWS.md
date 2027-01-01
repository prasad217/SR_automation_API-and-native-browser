# DEV7 Windows verification

**Offline tests passed with test harness adjustments. Native PAD and tenant acceptance remain open.** The [Guard 2 ZIP](Config_Automation_5_1_DEV7.zip) has SHA-256 `634a70f57303786911210ade2271f549f5afe2f4543a6a6e69beb2eb8afd8dc4`.

## Guard 2 update

Only LibraryLookupEngine changed among the six pages since d5c251f. The other five pages and all 14 runtime files match. The new guard uses a JSON envelope for the PowerShell output, checks rendered banner text and the HTTPS origin, and runs diagnostic probes only after the 12 failed attempts. The probes cannot approve a transfer.

Guard 2 passed the 81-case simulation matrix, all 16 comparison cases in isolated Chrome and 25 additional guard and diagnostic checks in both headless Chrome and jsdom. Windows readiness and local Analyze checks passed in standalone and resident modes. The browser tests used synthetic documents. See the [comparison and remaining limitations](pad-six-dev7/BROWSER_GUARD.md). The earlier Windows log below predates this change.

## Earlier RuntimeSetup import fix

The original line 8 was reported as Unknown action in PAD. The corrected page uses `File.ReadTextFromFile.ReadText` with `File.TextFileEncoding.UTF8`. The template and both static checks now enforce the corrected action. The build and Windows readiness checks passed after the change. The other five pages and all 14 runtime files are unchanged. Confirm the corrected import in PAD before running.

## Original build evidence

The six pages and 14 runtime files matched all 20 hashes in the supplied manifest. Rebuilding from the uploaded source in a clean directory produced the same hashes. The embedded package restored 14 files in 10 stages. Static checks counted 533 actions in six pages. Native import is a separate test.

## Windows run

Windows PowerShell 5.1.26100.9168, Python 3.12.7, Node 22.9.0 and jsdom 26.1.0 ran the offline suite. The [Windows log](DEV7_WINDOWS.log) records this run. The original results folder and VALIDATION.md describe the tests supplied with the archive.

| Check | Observed result |
|---|---|
| JavaScript regression | 519 passed, zero skipped |
| Boundary, local bulk and ownership | 10 passed |
| Windows startup and transport | Standalone and resident localhost runs passed. The resident worker completed six operations. |
| Five-module simulation | 25 runs, 5 verified creates, 5 same-ID updates and zero extra writes on repeated operations |
| Dependent set review | Two verified question edits, separate approval for four existing sets, 80 assignments and inactive status preserved. Refusal and changed-ID cases passed. |
| Recovery | 10 rejection and uncertainty cases, 2 UTF-8 PATCH checks, corrupt and missing checkpoint segment rejection |
| API inventory and bulk | 20 application field and offer checks, 66 bulk checks, 10 workbook checks |

The 25 runs used the standalone worker setting, real Windows DPAPI for synthetic credentials, a localhost selector and simulated remote transports and approvals. The tests never issued live SmartRecruiters changes.

## Windows findings

The original test suite encountered three Windows-specific problems. The checked-in test folder contains four small adjustments. The corrected ZIP includes those adjustments.

- `tests/idle-owner.ps1` releases the abandoned malformed-journal iterator before temporary directory cleanup. All nine admission checks had passed before cleanup failed.
- `tests/followup.cjs` uses an independent temporary backup path. Node rejected the previous sibling path as a copy into itself.
- `tests/host4.ps1` and `tests/worker-benchmark.py` retry reading a temporarily locked worker response within the original polling limit. They never resend the command.

**Worker caveat.** Windows denied reads briefly while the worker replaced its reply file. The corrected PAD RuntimeSetup action still polls that file. The test harness adjustment does not change the native PAD action. Start PAD with `SR_DISABLE_WORKER=1` for the standalone path until repeated native worker runs confirm file handoff. If a run stops during a save, inspect its checkpoint and reconcile the target before any retry.

In a separate local timing check, eight packet builds took 8.42 seconds using separate processes and 3.38 seconds with the resident worker, including startup and polling. Repeated assembly of four sets with the same 80 assignments took a median 2.09 ms in DEV6 and 1.22 ms in DEV7. These microbenchmarks exclude Chrome, remote service time and approvals.

## Reproduce

Use the extracted branch folder `pad-six-dev7` with the development dependencies described in [VALIDATION.md](pad-six-dev7/VALIDATION.md). Run `python tests/offline.py` for the Windows checks and `python tests/worker-benchmark.py` for the separate timing comparison. The Node and Python tools are for development only.
