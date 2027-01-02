# API4.3 | All full pages

## Embedded Main for a laptop without downloads

Use only where your organization permits pasted PAD flows, local script files and PowerShell execution. No download, online installer or manual runtime copy is needed for these options. Use GitHub's Copy raw file on **one** of these two text files. Copy.html and the older ZIP cover the separate manual installation options below.

- **[MAIN_EMBEDDED.txt](MAIN_EMBEDDED.txt)** is the complete flow. Paste it once into a blank Main in a fresh classic flow with Power Fx disabled. No subflows.
- **[PREPEND_SETUP.txt](PREPEND_SETUP.txt)** is only the preparation block. Insert it once before line 1 in an existing API4.3 Single Main. It can also be run alone in a blank flow to check installation without launching the app. Look for BundleState status READY. Do not combine it with MAIN_EMBEDDED.

At launch PowerShell checks 14 hashes in %LOCALAPPDATA%\SR_Universal\Runtime\v1.4.5-api4.3. If any files are missing, it reconstructs the bundled archive under SR_Universal\InstallStage, verifies its SHA-256 and all individual files, and adds only missing files. Existing mismatches stop preparation. The runtime persists across runs. An interruption may leave partial staging files. No execution policy changes, external downloads or automatic tenant writes are part of setup. Do not bypass corporate restrictions. If IT blocks the operation, stop and ask IT for approval.

Check for unknown actions before running. Keep reviewed writes off, use one worker and test only in authorized DEV. The first run can take longer than later launches. Windows PAD import and execution remain unverified.

## Alternative layouts with manual runtime installation

Use ONE option in a fresh classic PAD flow with Power Fx off. Use GitHub Copy raw file or the extracted Copy.html. These are alternate layouts of the same workflow. Do not run with unknown actions.

## A. Single Main
Paste [MAIN_FULL_PAGE.txt](MAIN_FULL_PAGE.txt) once into a blank Main. Nine short PowerShell actions use the same script variable and output name. The runtime path and file hash checks remain in the preceding Set variable actions.

## B. If PAD still reports Unknown action
In a fresh flow create one global subflow named RunLocalScript. In that subflow add Run PowerShell script from the PAD Actions pane manually. Set the script field to %LocalScriptText% using the variable picker and set the produced output variable to PowershellOutput. Leave the other settings at their defaults. Alternatively paste [RunLocalScript.txt](RunLocalScript.txt) if it is recognized. Use only one action. Paste [MAIN_SHARED.txt](MAIN_SHARED.txt) into the blank Main. This Main contains no imported PowerShell actions and calls your native subflow nine times in the workflow. Check for unresolved variables after both pages are present.

## C. Five complete pages
Create four global subflows and paste the corresponding complete file into each one. Use [WorkbookReader.txt](WorkbookReader.txt), [LibraryLookupEngine.txt](LibraryLookupEngine.txt), [ReportEngine.txt](ReportEngine.txt), and [DispatchRequest.txt](DispatchRequest.txt). Paste [MAIN_FIVE_PAGES.txt](MAIN_FIVE_PAGES.txt) into Main last. No split blocks are required.

## Before running
Download and extract API43_Full_Pages.zip. The same 14 runtime files are used by all options. If already installed from the previous Single Main package and hashes match, keep them.
Press Win+R, enter %LOCALAPPDATA% and open SR_Universal then Runtime. Create those folders if missing. Copy the included v1.4.5-api4.3 folder from SR_Universal/Runtime here. The result must contain %LOCALAPPDATA%\SR_Universal\Runtime\v1.4.5-api4.3\WorkbookReader_BootJson.ps1 and 13 other files. If that version folder already exists, compare files first and add only missing files if existing hashes match. Do not overwrite mismatches or modify any Runs, Locks or ConfigReviews folders. Get IT approval where required for local PowerShell scripts. Do not bypass policy.

Use an authorized DEV environment with reviewed writes OFF and one worker. Keep credentials in the local UI. Resolve previous checkpoints with their original flow. Native PAD, Windows PowerShell 5.1 and live services have not been tested.

Offline checks do not confirm Windows designer acceptance. Keep credentials in the local interface only.
