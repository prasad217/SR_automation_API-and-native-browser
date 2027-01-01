# Config Automation Studio 5.1 DEV7 Guard 2

**Six-page PAD development build with Create and Update enabled.** Use an authorized DEV tenant. This build can change live configuration after you approve a plan. Analyze is the default. This package was built privately from the DEV6 release and the earlier worker implementation. It does not update GitHub, your existing PAD flow or any tenant on download.

## Guard 2 browser update

See [the browser guard notes](BROWSER_GUARD.md) for the single-page replacement, diagnostic messages and Windows verification.

## Install

1. Extract the entire ZIP. If permitted, run `./Test-Readiness.ps1` in Windows PowerShell 5.1. It checks file integrity, parses PowerShell and tests local routing and workbook rules. No credentials are required for this check.
2. Create a new classic Power Automate Desktop flow with Power Fx disabled. Keep Main. Add five **global** subflows using the exact names below.
3. Copy the entire text of each matching file in `pages` into its empty action canvas. Paste Main last. If your clipboard retains old text, use `./Copy-PAD-Page.ps1` in STA Windows PowerShell, if permitted. It checks the selected file and reads back the clipboard. Do not paste into a PowerShell action editor.
4. Confirm all six tabs are present and the designer error list is clear. Run Main. The selector should show **API 5.1 DEV7** and **Analyze, Create, Update**. If you see Analyze only, stop and check all six tabs and the flow you opened. Use the six DEV7 pages together. The runtime is embedded.

| Paste order | Global subflow or Main | Static action count |
|---|---|---:|
| 1 | RuntimeSetup | 73 |
| 2 | WorkbookReader | 38 |
| 3 | LibraryLookupEngine | 186 |
| 4 | DispatchRequest | 113 |
| 5 | ReportEngine | 48 |
| 6 | Main | 86 |

## What changed in DEV7

- **Same-run set review.** In Update, select Screening Questions and Screening Question Sets together. When a verified question edit resolves a wording mismatch, the planner rereads the original workbook and refreshes the linked existing sets. A second approval lists eligible set names and IDs. Only Update is allowed in that pass. Declining leaves earlier question edits in place and cancels pending set edits. The first plan and report remain in the run directory as `plan-initial.json` and `report-initial.json`. Review the final combined `report.json`.
- **Limits of the refresh.** It runs once for `ASSIGNMENT_ID_MISMATCH` holds tied to verified screening question changes and a unique existing set name. A changed workbook, changed set ID or missing verified question link blocks the refreshed write. Other holds still need review. A missing question requires Create in a separate run. Check that all assignments and branching rules are correct before approving.
- **Speed and diagnosis.** A per-run PowerShell worker reuses a process for repeated local operations. If startup fails, the ordinary process path remains available. To troubleshoot, start PAD with the environment variable `SR_DISABLE_WORKER=1`. Indexed question lookup, targeted detail reads and separate storage for large checkpoint entries reduce repeated work. In the run folder open `timing.html` for live timings and `performance.json` for the underlying figures. Timings can overlap.
- **API editor recovery.** After a definite rejection, choose **Reconcile pending change**. For an unchanged baseline with no receipt, review the rejected action, confirm the exact company ID and choose **Archive rejection without saving**. Then preview again. A lost response, server error or changed baseline cannot be cleared this way. Stop and verify the target before recovery. Job field and value PATCH requests now use JSON Patch with UTF-8.
- **Rate limits.** When an API editor write returns HTTP 429 with Retry-After, new single and bulk editor writes for that company wait until the local deadline, even if the batch is cancelled. No automatic write retry occurs. A bulk refusal stops further waves. Reconcile uncertain rows, preserve verified rows, cancel unsent work and start a fresh preview after the wait. This local control does not coordinate with other computers or schedule browser traffic.

## Application fields and offers

Use **API inventory and editor** below the five main modules. Select Application fields, Application field values or Offer properties from the inventory list. You can use this panel without selecting a main module. The inventory and single-record editor share a selection. The Excel bulk editor takes its operations from each workbook row.

1. Connect to the intended DEV company. Load Application fields to inspect field IDs, names, keys and types. Use Analyze with a reference to inspect one definition. Offer properties use a category/key reference.
2. Choose Application field values. Enter the existing parent field ID or its exact label. Load inventory to see the current options. Use the ID when labels are ambiguous. Value writes require an existing SINGLE_SELECT parent.
3. For Create, enter the new option label. For Update, use the current option ID as the reference and set the new label. Preview and check the parent, current value and proposed label. Approving the preview can make a real change. Check the resulting ID and state.
4. For bulk runs, use the API Bulk sheet in the two API_Application workbooks. Trial Channel, contract/period and option4 are synthetic references. Replace those with verified DEV references before previewing. For Update, substitute the ID returned after Create. Remove unrelated Analyze rows if those records do not exist. Preview again before approval.
5. After an uncertain result, reconcile the existing review before any further save. A repeat using the same value ID and label produces no extra write. After a rename the old label may no longer resolve.

## Browser connection and workbook processing

- Main uses the unique local selector URL for this run. It checks the exact URL and module controls before navigating that tab to SmartRecruiters. Leave the selector open. Use the signed-in Chrome profile with the Power Automate extension. Access Groups alone stays on the selector.
- A failed attach happens before workbook processing. Check the Chrome profile that opened the selector, extension access to localhost and SmartRecruiters, and PAD connection. Restart Main for a new selector URL. The URL check cannot repair a disconnected extension.
- Windows PowerShell 5.1 now preserves source order within each bulk phase. Analyze reports PLANNED consistently in the result and dashboard. Empty selected modules are listed separately.
- Create and Update both have approval and readback. There is no Analyze prerequisite. Supported operations are listed below.

## Before running

Use a separate flow and new DEV7 run directory. Keep your existing flow for rollback. You can use Create and Update directly. Analyze is optional. A preview is a plan and approval can make real changes. For existing sets, choose Update after reviewing the current IDs, assignments and inactive status. Keep the earlier flow and its run folders together for rollback. Restoring that flow cannot undo tenant changes.

## Check one DEV record

Use one signed-in SmartRecruiters Chrome tab with the Power Automate extension enabled in that profile. Close unrelated tenant tabs. Check the tenant banner.

1. Choose **Screening Questions** alone. Use `samples/01_Create.xlsx`. Confirm the name in A2 is unused in your DEV library. If you change it, make the same change in both files. Each file has one synthetic record. Neither file selects the operation.
2. Choose **Create**, confirm the exact target, and select **Preview Create plan**. Check the dashboard and `plan.json`. Expect one new information statement. Decline the first preview if testing cancellation. Approve only if the record and tenant are correct and you intend to save. Check the created ID and wording in SmartRecruiters.
3. Start a fresh run with `samples/02_Update.xlsx`. Choose **Update** and preview one existing record. Check that only the wording changes and that the ID matches step 2. Approve and independently check the same ID and the new wording.
4. Repeating that Update should show an existing match with no new save. A missing Update target is held. Use a separate Create plan for a genuinely missing record.

## Paired test workbooks

Use the Create and Update files with the same prefix. The workbooks contain synthetic data. Choose the operation in the selector. Only use disposable DEV records when testing an approved change.

| Prefix | Module | Expected change |
|---|---|---|
| None | Screening Questions | Edit the information text |
| Job_ | Job-Specific Questions | Edit the information text |
| Set_ | Screening Question Sets | Keep the set inactive and make the linked question required |
| Group_ | Access Groups | Switch the country restriction |
| Template_ | Communication Templates | Edit the email subject and body |

The set references the screening question by name. Keep that name synchronized across the two pairs. Replace Fixtureland and Example Isles with valid DEV values before previewing group, set or template samples against a tenant. Keep scope unchanged for a template Update.

## Operation coverage

| Selected module | Create | Update |
|---|---|---|
| Screening Questions | Custom questions | Matching editable questions |
| Job-Specific Questions | Supported question types | Matching editable questions |
| Screening Question Sets | Complete sets | Matching complete sets |
| Access Groups | Restricted groups through public API | Matching restricted groups with verified criteria |
| Communication Templates | Restricted generic single-language email template | Existing generic email subject and body under unchanged scope. Experimental V2 API route. |

Access Groups require the company connection and explicit confirmation. Mixed selections require the same API company and browser tenant ID. Even API-only runs attach PAD to Chrome for the local planner. For email Update, use a matching API connection and signed-in browser. Check Message Templates read and write permissions. Only a single default language and one email channel are supported. The public PUT payload is inferred and needs DEV acceptance. Use a disposable DEV template first.

### Additional API operations

Open **Connect API / inventory and bulk**. Connect using your authorized DEV credentials in the local UI. Confirm the exact authenticated company. The panel has its own review and approval controls, independent of the main mode.

| Inventory | Create | Update |
|---|---|---|
| Departments | Yes | Unavailable |
| Job Fields | Yes | Rename and activate |
| Job Field Values | Yes | Rename |
| Hiring Processes | Unavailable | Unavailable |
| Application Fields | Definitions are read-only | Definitions are read-only |
| Application Field Values | Add option to a single-select field | Rename a single-select option |
| Offer Properties | Inventory only | Inventory only |

Preview the **API Bulk** sheet in `samples/API_Bulk_Sample.xlsx` with one worker and reviewed writes unchecked. It contains example identifiers and may show unresolved dependencies in your company. Review each row, map identifiers to real DEV records and preview again before authorizing any changes. The bulk editor limits each workbook batch to 1,000 rows and three workers. The main question workflow uses its own planner.

Job-Specific Question Sets, Application Field definitions and Offer Templates still lack verified administration workflows in DEV7. The editor manages the options of an existing application field. It cannot add a new field, set field placement or create an offer document template.

## Existing sets and recovery

- Keep your four previously created sets. Create only genuinely missing questions first. Use Update for existing sets. Review membership, organization criteria, branching and required flags before approval. Check Active carefully. An explicit Yes can trigger activation. Keep existing inactive test sets inactive until reviewed.
- For a wording change, use the combined Update workflow above. For any remaining hold, inspect the exact source row and the library. Correct Question Category in the source for CATEGORY_REVIEW. Never assign a duplicate by position.
- Approval covers eligible rows in the displayed batch. Other rows may be held. The batch is not atomic. A finished flow can include skipped or failed records.
- For a lost response, check `%LOCALAPPDATA%\SR_Universal\Runs\<run ID>` and the target before continuing. Never repeat Save manually. Resume only a DEV7 checkpoint with the previous worker stopped, the same mode, modules and exact target. Reconnect if API credentials are required. An existing lock can require 120 seconds of inactivity. Resume can continue previously approved work. Never mix earlier checkpoints or pages.
- Keep credentials out of workbooks. Workbooks and reports remain local and may contain business data.

See VALIDATION.md for evidence and limitations. Windows PAD and live tenant acceptance remain open.
