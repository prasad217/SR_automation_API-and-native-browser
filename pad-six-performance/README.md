# Config Automation Studio · API 4.4

[Open the six full paste files](pages) · [Test results](VALIDATION.md) · [Previous six-page build](../pad-six)

This is a development candidate. It retains workbook rules, the local credential form, public API operations, signed-in browser automation and independent verification. The performance work targets browser question sets. See [Windows results](WINDOWS.md). The nine-stage setup is included in these six pages. Do not mix in the older optional startup-fix page. End-to-end Designer acceptance is pending.

## Install from GitHub

Create a separate classic desktop flow with Power Fx off. Keep the default Main tab. Add five **global** subflows using the exact names below before pasting. The six tabs share variables.

On each GitHub file, use **Copy raw file** and press Ctrl+V in the empty PAD action area. Paste once per tab. Use all six files from this folder, with Main last. Leave your original flow intact.

| Order | Tab | Work |
|---|---|---|
| 1 | [RuntimeSetup](pages/RuntimeSetup.txt) | Verify the embedded runtime |
| 2 | [WorkbookReader](pages/WorkbookReader.txt) | Open the selector and load the workbook |
| 3 | [LibraryLookupEngine](pages/LibraryLookupEngine.txt) | Validate the browser target and plan the next step |
| 4 | [DispatchRequest](pages/DispatchRequest.txt) | Carry out the browser request or read group |
| 5 | [ReportEngine](pages/ReportEngine.txt) | Handle approval, direct API calls, checkpoints and reports |
| 6 | [Main](pages/Main.txt) | Validate all pages and coordinate the run |

No ZIP or separate installer is needed on the PAD laptop. On first use, the flow assembles 14 local files under `%LOCALAPPDATA%\SR_Universal\Runtime\v1.4.6-api4.4`. Use only where local PowerShell, local file creation and the configured browser integration are authorized. Subsequent starts verify and reuse those files. No project runtime is fetched over the network.

## First test

1. Confirm **Subflows (6)** with no unknown action. Run Main and cancel the selector to test installation. The selector should display **API 4.4 · Grouped reads**.
2. Run again with a synthetic workbook and **Analyze** in an authorized test environment. For browser modules, keep one intended Settings tab signed in and confirm its exact target. API credentials belong only in the local form. Avoid a mixed run if the authenticated company identifier and browser tenant ID differ.
3. Check categories, unresolved references, omissions, duplicate matches, organization criteria and activation settings. Review rows are processed but remain unverified. Approving a subset can leave omitted questions out of a set.
4. For a separate approved write test, use new synthetic names and keep activation off. Verify the persisted question IDs, assignment order and inactive status independently. Do not repeat a previous Create just to test speed.

## Recovery and timing

Keep existing checkpoints with their original flow. Resume an API 4.4 run only with these matching pages after the prior execution stops. Never start two flows for the same target. An interrupted save requires reconciliation. A verified inactive record already exists.

The run folder under `%LOCALAPPDATA%\SR_Universal\Runs` contains the dashboard, checkpoint and journal. The dashboard shows the latest recorded activity, with a snapshot of outcomes. For up to ten rows it updates the report on each outcome. Large batches retain periodic snapshots. A halted run can require inspection of the journal even if no errors file exists yet.

For a speed comparison, time cold setup separately. Run Analyze three times per version using the same workbook, selection, company and designer Run delay. Compare warm runs and exclude the time spent making choices. Analyze exercises planning only. Measure write performance separately using disposable DEV records.

The local journal contains configuration data. Keep it private. For diagnosis use only aggregate counts, durations and stages, never workbook data, tokens, cookies or request bodies.
