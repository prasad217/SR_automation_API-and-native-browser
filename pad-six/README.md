# Six-page desktop flow

[Open the six paste files](pages) • [Test evidence](VALIDATION.md)

This build splits the [sets-test single page](../single-main-api43/sets-test/MAIN_SETS_TEST.txt) into **Main plus five global subflows**. Main coordinates setup, browser attachment and execution. The runtime and write rules are identical to the source build. The split makes each paste smaller and makes it easier to see where execution is waiting. It does not establish a speed improvement.

## Import into a separate flow

1. Create a **new classic desktop flow** with Power Fx off. Keep the default Main. Keep the old flow for its existing runs and checkpoints.
2. Add five **global** subflows using the names in the first five rows. Create them all before pasting. The pages share variables by name. Local subflows will not work.
3. Open each link below, click **Copy raw file** in GitHub and paste with Ctrl+V into the blank action area on the corresponding tab. Use one whole file per tab. Paste Main last. Do not paste into the PowerShell editor or append to other actions.

| Order | File and exact tab name | Purpose |
|---|---|---|
| 1 | [RuntimeSetup](pages/RuntimeSetup.txt) | Check the runtime, assemble missing files and verify hashes |
| 2 | [WorkbookReader](pages/WorkbookReader.txt) | Open the local selector and prepare the workbook or checkpoint |
| 3 | [LibraryLookupEngine](pages/LibraryLookupEngine.txt) | Check the browser target, load the workbook and plan work |
| 4 | [DispatchRequest](pages/DispatchRequest.txt) | Handle the approved browser request and its response |
| 5 | [ReportEngine](pages/ReportEngine.txt) | Manage decisions, direct API work, checkpointing and reports |
| 6 | [Main](pages/Main.txt) | Check the five page identifiers and coordinate the run |

4. After all six pastes, confirm the designer shows **Subflows (6)** and resolve any unknown action or missing subflow before running. Save and run from Main. Never run the helper tabs individually.
5. For the first test, wait for the local selector, then **Cancel**. No workbook or credentials are required for this check. Then run again using a synthetic workbook and **Analyze** in an authorized test environment. Confirm the intended company, resolved questions, omissions, conflicts and set activation state before considering a separate approved write test.

The first run assembles the embedded files under `%LOCALAPPDATA%\SR_Universal\Runtime\v1.4.5-api4.3-fast2` if missing. Later runs reuse the verified files. No separate ZIP, PowerShell installer, Python, Node or manual folder copy is needed on the PAD computer. Local PowerShell execution, creation of local runtime files and the configured browser integration must be permitted by your organization. The local selector accepts credentials. Keep secrets out of flow text, screenshots and logs shared with others.

## Troubleshooting

- **Nothing pasted or Unknown action**. Confirm classic mode, use Copy raw file, and click the blank action area. The PowerShell row should appear as Run PowerShell script. If it fails, retain the old flow and record the tab name and first affected action with sensitive data hidden.
- **Missing or incorrect page**. Compare the global tab names, clear the affected tab in this new flow, and paste its complete file from the same revision. Never mix single-page or previous five-page files into this set.
- **Runtime hash mismatch**. Setup stops before replacing an altered file. Preserve existing runs and resolve the installation issue with the authorized administrator.
- **Waiting during analysis**. Check the Resolve workbook references tab and the local approval dialog. Watch ProgressText, EngineCycle and ReceiveIndex. One cycle can include many transfer chunks.
- **Stopped after approval**. Keep the original run folder. Check journal.jsonl and the report for outstanding write intents and existing records. Reconcile uncertain saves in the original flow before starting another Create. A verified inactive set already exists.
