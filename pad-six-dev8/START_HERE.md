# Config Automation Studio 5.1 DEV8.1

For an existing DEV8.1 flow, replace only [RuntimeSetup](pages/RuntimeSetup.txt). Read [the recovery notes](REPLY_FIX.md) before restarting. For a new flow use the [complete six-page set](HANDOFF.md). Start with Analyze for the timing test.

Six classic PAD pages with Analyze, Create and Update. A confirmed write can change tenant configuration. Start in a separate flow on an authorized DEV tenant. Downloading this package makes no tenant or GitHub changes.

## One workbook and one review

1. Install the six pages below. Run Main. The selector shows 14 checkboxes. Job-Specific Question Sets and Offer Templates are disabled with reasons. Application Field definitions and Application Field Values are separate choices.
2. Choose the modules and operation. The selector requests the appropriate browser session, public API connection or both. For a mixed run use the exact same tenant ID in both. The Chrome extension still hosts the local planner for API-only selections.
3. Choose one workbook in **Implementation workbook**. Retain the usual named sheets for questions, sets, groups and email templates. For the seven additional API selections put the relevant rows in one visible, unmerged sheet named **API Bulk**. See the sample below. Leave the separate editor closed for this workflow.
4. Start the plan. Review module counts, rows on hold, proposed changes, generated field activations, question defaults and target IDs in dashboard.html and plan.json. Correct any ambiguous matches. Analyze submits no saves. Create and Update ask once for the eligible combined plan. Declining sends no initial writes. A refreshed set plan that becomes eligible only after question changes needs a new decision because the scope changed.
5. Additional API rows run sequentially first with fresh checks and readback. The existing planner then handles groups, questions, sets and templates. These changes are not an atomic transaction. An uncertain API result stops later dispatch. Preserve the run folder, verify the target and inspect the API Bulk checkpoint before resuming. Prior verified changes remain in place.

### Workbook layout

Use `samples/Unified_DEV8.xlsx` as a synthetic layout example. It contains two screening questions, eight job-specific questions, four inactive sets and four API rows. Change Fixtureland and all other placeholders before using real tenant data. The sample sets reference only two questions each. They do not represent your four existing sets.

For API Bulk, use these headers on row 1 in the same order.

| Module | Operation | Reference | Label | Parent | Category | Visible |
|---|---|---|---|---|---|---|
| Departments | Create | | Demo Department | | | |
| Job Fields | Create | | Demo Role | | job | Yes |
| Job Field Values | Create | | Demo Assistant | Demo Role | | |
| Hiring Processes | Analyze | Standard | | | | |

Choose literal values, no hidden rows or formulas. Use Text for IDs. Analyze can preview proposed changes without writing. In Create or Update, align the workbook's Operation with the mode. Use Analyze on a row to request a read only. Use the current record ID under Reference when updating. Value rows require the correct Parent. Do not split field creations from dependent options without resolving the parent first. A new field may require a generated activation, which appears in the preview.

Only checked modules can execute. A missing or invalid row may be held. Related job field and option operations can be held together. A bad tenant, lost connection, damaged workbook or uncertain save can stop the whole run. Check every eligible row. A single held row does not cancel other eligible changes. If no row exists for a top-level API selection, Analyze can show an inventory count. Value selections require a parent. The API Bulk input limit is 1,000 rows.

## Access Groups with duplicate company names

Install all six DEV8.1 pages together in a separate flow. Keep each older flow with its original run directory and checkpoints.

Use the **Access Groups** tab in `samples/Group_Company_Pairs.xlsx` as a layout example. The entries are fictional. The connected API tenant determines where actions run. The Company ID in a workbook row restricts which company values that Access Group covers.

| Access Group Name | Description | Company ID | Company Name |
|---|---|---|---|
| Demo Team 1 | First company | 1001 | ABC Limited |
| Demo Team 2 | Second company | 1002 | ABC Limited |
| Demo Combined | Both companies | 1001;1002 | ABC Limited;ABC Limited |

- Use **one row per Access Group**. For multiple companies in one group, list the IDs and names in matching order, repeating any shared name. Two definitions with the same group name remain blocked. The example shows alternatives. Keep only the groups you intend to configure.
- Format identifiers as Excel **Text** to retain leading zeros. For a single Company or Company Name organization field, the paired Company ID column accepts the exact stored value ID or a unique exposed code (code, externalCode or crossSystemDataCode). Both must identify the same record if both match. The name must agree with that record. No match by position. This cannot look up a separate SAP mapping table.
- To force a particular identifier type, use the exact field label followed by `[ID]` or `[Code]`, such as `Org Field: Company Name [ID]`. Use the exact label in your tenant. If Company ID and Company Name are separate organization fields, each is a separate restriction.
- Add the other required organization criteria for your tenant. Avoid All unless you intend to allow every value of that field. The example assumes only Company Name. In Update, include every intended restriction and compare previous and proposed values carefully. The payload replaces the group criteria.
- Choose Access Groups and verify the API tenant once. Preview the plan. For each group inspect `criteriaResolution` in `plan.json`. Check the input, matchedBy, label and stored id. If an ID is missing, duplicated or disagrees with a name, correct the source before approval. The whole batch can contain both eligible and held groups.
- When you approve, DEV8 fetches current values again and compares the proposed payload to the approved one. It reads back the saved group independently. An uncertain save requires reconciliation. Never click Save a second time to test it.

## Check the two question sheets

1. Open `DEV8_Question_Check.html` in Chrome or Edge. Choose your .xlsx file. This optional check runs locally. It reads visible question definitions and leaves Excel untouched. Clear **Only rows needing attention** to see applied defaults. The PAD preview also checks live matches and additional worksheets.
2. The previous parser required Question Category on every definition. You can leave that column out of both question sheets. Missing or blank categories now use **Custom**. Standard questions and recognized preconfigured sections are protected. A Custom override inside a preconfigured section is held. Crossed-out names and wording using Excel strikethrough are skipped. Check unusual formatting manually.
3. In **Job Specific Questions**, the pictured F4 through F7 use Free Text. A missing size uses **Small**. Review F8 through F21 individually. A missing Field Type stays on hold. No value is copied from the row above unless the cells are actually merged.
4. In **Screening Questions**, a blank Diversity Question? defaults to **No**. Explicit Yes and existing sizes take priority. Use the selector to change the blank diversity or size policy. Check these defaults carefully in Update because they may differ from the existing record.
5. Exact single-select `Yes,No` becomes two options. For other plain comma lists, check **Commas separate dropdown answers** only after confirming that every affected comma separates options. Use an explicit Answer Delimiter per row for mixed formats. Check row 5 for a possible mismatch between wording and hours options. Names longer than 100 characters are held. Keep any renamed question synchronized with its set references.
6. For standard tab names and inline options, you can select **Read only selected question tabs and the screening master for sets**. Leave this off for extra answer sheets, renamed tabs or additional tables. For the first preview select only the two question modules. Use Create for missing questions and Update for existing ones. Keep the four existing sets out of Create.

## Install

1. Extract the entire ZIP. If permitted, run `./Test-Readiness.ps1` in Windows PowerShell 5.1. It checks file integrity, parses PowerShell and tests local routing and workbook rules. No credentials are required for this check.
2. Create a new classic Power Automate Desktop flow with Power Fx disabled. Keep Main. Add five **global** subflows using the exact names below.
3. Copy the entire text of each matching file in `pages` into its empty action canvas. Paste Main last. If your clipboard retains old text, use `./Copy-PAD-Page.ps1` in STA Windows PowerShell, if permitted. It checks the selected file and reads back the clipboard. Do not paste into a PowerShell action editor.
4. Confirm all six tabs are present and the designer error list is clear. Run Main. The selector should show **API 5.1 DEV8** and **Analyze, Create, Update**. If you see Analyze only, stop and check all six tabs and the flow you opened. Use the six DEV8 pages together. The runtime is embedded.

| Paste order | Global subflow or Main | Static action count |
|---|---|---:|
| 1 | RuntimeSetup | 73 |
| 2 | WorkbookReader | 38 |
| 3 | LibraryLookupEngine | 185 |
| 4 | DispatchRequest | 113 |
| 5 | ReportEngine | 45 |
| 6 | Main | 91 |

## Dependencies and recovery

- **Same-run set review.** In Update, select Screening Questions and Screening Question Sets together. When a verified question edit resolves a wording mismatch, the planner rereads the original workbook and refreshes the linked existing sets. A second approval lists eligible set names and IDs. Only Update is allowed in that pass. Declining leaves earlier question edits in place and cancels pending set edits. The first plan and report remain in the run directory as `plan-initial.json` and `report-initial.json`. Review the final combined `report.json`.
- **Limits of the refresh.** It runs once for `ASSIGNMENT_ID_MISMATCH` holds tied to verified screening question changes and a unique existing set name. A changed workbook, changed set ID or missing verified question link blocks the refreshed write. Other holds still need review. A missing question requires Create in a separate run. Check that all assignments and branching rules are correct before approving.
- **Speed and diagnosis.** A per-run PowerShell worker reuses a process for repeated local operations. If startup fails, the ordinary process path remains available. To troubleshoot, start PAD with the environment variable `SR_DISABLE_WORKER=1`. Indexed question lookup, targeted detail reads and separate storage for large checkpoint entries reduce repeated work. In the run folder open `timing.html` for live timings and `performance.json` for the underlying figures. Timings can overlap.
- **API editor recovery.** After a definite rejection, choose **Reconcile pending change**. For an unchanged baseline with no receipt, review the rejected action, confirm the exact company ID and choose **Archive rejection without saving**. Then preview again. A lost response, server error or changed baseline cannot be cleared this way. Stop and verify the target before recovery. Job field and value PATCH requests now use JSON Patch with UTF-8.
- **Rate limits.** When an API editor write returns HTTP 429 with Retry-After, new single and bulk editor writes for that company wait until the local deadline, even if the batch is cancelled. No automatic write retry occurs. A bulk refusal stops further waves. Reconcile uncertain rows, preserve verified rows, cancel unsent work and start a fresh preview after the wait. This local control does not coordinate with other computers or schedule browser traffic.

## Application fields and offers

For standalone work open **API inventory and editor** below the checkboxes. Select Application fields, Application field values or Offer properties from the inventory list. You can use this panel without selecting a main module. The inventory and single-record editor share a selection. The Excel bulk editor takes its operations from each workbook row.

1. Connect to the intended DEV company. Load Application fields to inspect field IDs, names, keys and types. Use Analyze with a reference to inspect one definition. Offer properties use a category/key reference.
2. Choose Application field values. Enter the existing parent field ID or its exact label. Load inventory to see the current options. Use the ID when labels are ambiguous. Value writes require an existing SINGLE_SELECT parent.
3. For Create, enter the new option label. For Update, use the current option ID as the reference and set the new label. Preview and check the parent, current value and proposed label. Approving the preview can make a real change. Check the resulting ID and state.
4. For bulk runs, use the API Bulk sheet in the two API_Application workbooks. Trial Channel, contract/period and option4 are synthetic references. Replace those with verified DEV references before previewing. For Update, substitute the ID returned after Create. Remove unrelated Analyze rows if those records do not exist. Preview again before approval.
5. After an uncertain result, reconcile the existing review before any further save. A repeat using the same value ID and label produces no extra write. After a rename the old label may no longer resolve.

## Browser connection and workbook processing

- Main uses the unique local selector URL for this run. It checks the exact URL and module controls before navigating that tab to SmartRecruiters. Leave the selector open. Use the signed-in Chrome profile with the Power Automate extension. API-only runs stay on the selector.
- A failed attach happens before workbook processing. Check the Chrome profile that opened the selector, extension access to localhost and SmartRecruiters, and PAD connection. Restart Main for a new selector URL. The URL check cannot repair a disconnected extension.
- Analyze reports PLANNED consistently in the result and dashboard. Empty selected modules are listed separately.
- Create and Update both have approval and readback. There is no Analyze prerequisite. Supported operations are listed below.

## Before running

Use a separate flow and new DEV8.1 run directory. Keep your existing flow for rollback. You can use Create and Update directly. Analyze is optional. A preview is a plan and approval can make real changes. For existing sets, choose Update after reviewing the current IDs, assignments and inactive status. Keep the earlier flow and its run folders together for rollback. Restoring that flow cannot undo tenant changes.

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

Select these modules in the main checklist for a shared workbook approval. The optional standalone API editor has separate review and approval controls.

| Inventory | Create | Update |
|---|---|---|
| Departments | Yes | Unavailable |
| Job Fields | Yes | Rename and activate |
| Job Field Values | Yes | Rename |
| Hiring Processes | Unavailable | Unavailable |
| Application Fields | Definitions are read-only | Definitions are read-only |
| Application Field Values | Add option to a single-select field | Rename a single-select option |
| Offer Properties | Inventory only | Inventory only |

Preview the **API Bulk** sheet in `samples/API_Bulk_Sample.xlsx` with one worker and reviewed writes unchecked. It contains example identifiers and may show unresolved dependencies in your company. Review each row, map identifiers to real DEV records and preview again before authorizing any changes. The bulk editor limits each workbook batch to 1,000 rows and three workers. The combined workbook uses one API worker.

Job-Specific Question Sets, Application Field definitions and Offer Templates still lack verified administration workflows in DEV8. The editor manages the options of an existing application field. It cannot add a new field, set field placement or create an offer document template.

## Existing sets and recovery

- Keep your four previously created sets. Create only genuinely missing questions first. Use Update for existing sets. Review membership, organization criteria, branching and required flags before approval. Check Active carefully. An explicit Yes can trigger activation. Keep existing inactive test sets inactive until reviewed.
- For a wording change, use the combined Update workflow above. For any remaining hold, inspect the exact source row and the library. For CATEGORY_REVIEW, check the explicit category for an unsupported value. Never assign a duplicate by position.
- Approval covers eligible rows in the displayed batch. Other rows may be held. The batch is not atomic. A finished flow can include skipped or failed records.
- For a lost response, check `%LOCALAPPDATA%\SR_Universal\Runs\<run ID>` and the target before continuing. Never repeat Save manually. Resume only a DEV8 checkpoint with the previous worker stopped, the same mode, modules and exact target. Reconnect if API credentials are required. An existing lock can require 120 seconds of inactivity. Resume can continue previously approved work. Never mix earlier checkpoints or pages.
- Keep credentials out of workbooks. Workbooks and reports remain local and may contain business data.

See VALIDATION.md for evidence and limitations. Windows PAD and live tenant acceptance remain open.
