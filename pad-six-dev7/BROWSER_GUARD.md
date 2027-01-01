# DEV7 browser guard repair

Use this page with DEV7 and the earlier corrected RuntimeSetup page. If that setup page is already installed, replace only the complete LibraryLookupEngine action list. Expect 186 actions in this subflow, 544 across all six. Save the flow after checking the error list and start Main from the beginning. Use Analyze with one synthetic screening question for the first test. Do not resume a failed action in isolation.

## Comparison and decision

Use Guard 2 for a controlled native Analyze test. The 175-action page at commit d5c251f failed to parse with LF and CRLF suffixes in six of nine synthetic input combinations. The three corrected pages each passed the 81-case matrix with zero syntax failures. The matrix uses three identities, three output endings and nine browser conditions. The comparison harness provides a rendered-text shim in jsdom. We also ran Guard 1 with its original harness.

| Candidate | Actions | Matrix | Additional Chrome checks | Diagnostics after a failed guard |
|---|---:|---:|---:|---|
| Uploaded Guard 1 | 185 | 81/81 | 10/16 | Constant-text check on object placeholder |
| Earlier local fix | 181 | 81/81 | 16/16 | Host and route |
| Guard 2 | 186 | 81/81 | 16/16 | Constant text, host and route |

The Chrome comparison supplied the same 16 inputs to each exported guard. Guard 1 accepted a nonstandard HTTPS port and five cases involving hidden text. A visible parent can include hidden child text in textContent. Guard 2 requires rendered text as well as the original match. It preserves the UTF-8 JSON handoff, 12 attempts, initial and later checks, cleanup before diagnostic calls and the stop on failure. The worker paths, Create and Update logic, runtime and other five PAD pages are unchanged.

To reproduce the comparison, set GUARD_CHROME to the Chrome executable and run python tests/compare-guards.py with one or more exported LibraryLookupEngine.txt paths, placing Guard 2 last. The test uses an isolated temporary profile, a local synthetic document and supplied locations. It reports failures per candidate and asserts that the last candidate passes.

## What the screenshot establishes

Line 56 in the original LibraryLookupEngine is the deliberate stop after 12 failed browser checks. In an unmodified DEV7 run, Main already attached to the local selector and attempted to navigate to Settings. This stop precedes transfer of the workbook into the page and the main write approval. The local selector may have staged the workbook and probed API access. The screenshot gives no evidence of a save in this phase.

The original guard returns text. It never intentionally returns [object Object]. That placeholder cannot establish whether the tenant matched. The local run logs available for inspection were from 1.3.3. No DEV7 execution record was available to establish the exact cause on the affected PC.

## Reproduced fault

The old page passed PowerShell stdout directly into a single-quoted JavaScript string. On Windows PowerShell 5.1 the extracted encoder produced Base64 followed by CRLF. Injecting this output untrimmed gave a JavaScript syntax error before the guard could catch it. A single-line packet compiled. An LF-only suffix also failed. The native PAD host can handle output differently, so this is a demonstrated failure mode and a plausible explanation.

The corrected page passes a JSON envelope through PAD's JSON parser and substitutes just the Base64 field. It also checks the rendered tenant text in addition to the original identity checks. A hidden banner inside a visible container could previously pass. The page still requires an approved HTTPS host, a Settings path and a matching visible target. It rejects login screens, visible interruption alerts and unrelated blocking dialogs. After 12 failed attempts a constant-text probe checks the Chrome connection. A separate page probe checks the route if the first probe succeeds. Neither can authorize workbook transfer.

## Reading a failure

| Result | Next check |
|---|---|
| GUARD_BRIDGE | The constant-text probe did not return the expected string. Check extension access on the active profile and any managed browser restrictions with IT. |
| GUARD_SCRIPT | Chrome returned plain text but the tenant script returned an object. Verify the pasted page and inspect the separate page test. |
| CHECK_HOST_OR_SIGN_IN | Inspect sign-in and the active tab. The page is outside the expected host. |
| CHECK_SETTINGS_ROUTE | Confirm the signed-in tab reaches SmartRecruiters Settings and stays there. |
| SETTINGS_SCRIPT_OK | A short script executed in Settings. Read the separate tenant check. This result alone gives no permission to proceed. |
| IDENTITY_DECODE | Restart from Main with matching pages and verify the replacement action list. |
| Expected ID missing or banner changed | Verify the exact visible company and environment. A bare ID requires a test label with the parenthesized ID. For a full banner use its exact text including the ID. |
| Authentication or blocking dialog | Resolve the indicated interruption in the approved profile and restart from Main. |

If another failure occurs, retain both diagnostic labels and the correlation ID. Avoid sharing credentials, identity packets, workbook contents or full checkpoint files. The worker setting SR_DISABLE_WORKER=1 addresses a separate file lock issue. It cannot repair this browser check.

## Verification

The page was extracted from the build and exercised in jsdom and isolated headless Chrome 159.0.8154.113. All 25 synthetic DOM and diagnostic cases passed in each. Tests cover ID-only, exact Unicode banners, test labels, hidden and changed text, shadow DOM, wrong origins, nonstandard ports, sign-in, alerts, dialogs and a corrupt packet. The real Windows PowerShell encoder ran for five target variants with four output endings each. Only identity data appeared in the packet. The simulated page location was supplied by the test. No SmartRecruiters network request or actual PAD extension injection was performed.

Windows readiness passed. Localhost Analyze simulations passed in standalone and resident worker modes with zero writes. Those simulations substitute the live browser and do not validate native PAD injection. Only LibraryLookupEngine.txt differs among the 20 manifest files from the corrected RuntimeSetup release. The runtime and other five pages match. Historical results in the archive predate this fix. Native paste, browser extension injection, signed-in tenant visibility and live execution still require acceptance.

Run python tests/guard-transport.py for the jsdom checks. With GUARD_CHROME set to your Chrome executable, python tests/guard-transport.py --chrome repeats the checks in a temporary profile.

## Research

- [Microsoft browser automation actions](https://learn.microsoft.com/en-us/power-automate/desktop-flows/actions-reference/webautomation) describes the JavaScript action and its return value.
- [Microsoft on blocked JavaScript injection](https://learn.microsoft.com/en-us/troubleshoot/power-platform/power-automate/desktop-flows/browser-automation/js-not-executed) describes extension interference.
- [Microsoft on Manifest V3](https://learn.microsoft.com/en-us/power-automate/desktop-flows/manifest) describes the managed Developer Tools policy limitation.
- [Power Platform community report on line endings in PowerShell output](https://community.powerplatform.com/forums/thread/details/?threadid=33a56808-d707-4b43-82cb-313f3e8821ac) describes the output handling issue. Our test reproduced the effect on JavaScript compilation independently.
