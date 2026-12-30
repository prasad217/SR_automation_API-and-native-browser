# API4.3 | All full pages

Use ONE option in a fresh classic PAD flow with Power Fx off. Use GitHub Copy raw file or the extracted Copy.html. These are alternate layouts of the same workflow. Do not run with unknown actions.

## A. Single Main
Paste [MAIN_FULL_PAGE.txt](MAIN_FULL_PAGE.txt) once into a blank Main. Nine short PowerShell actions use the same script variable and output name. The runtime path and file hash checks remain in the preceding Set variable actions.

## B. If PAD still reports Unknown action
In a fresh flow create one global subflow named RunLocalScript. In that subflow add Run PowerShell script from the PAD Actions pane manually. Set the script field to %LocalScriptText% using the variable picker and set the produced output variable to PowershellOutput. Leave the other settings at their defaults. Alternatively paste [RunLocalScript.txt](RunLocalScript.txt) if it is recognized. Use only one action. Paste [MAIN_SHARED.txt](MAIN_SHARED.txt) into the blank Main. This Main contains no imported PowerShell actions and calls your native subflow nine times in the workflow. Check for unresolved variables after both pages are present.

## C. Five complete pages
Create four global subflows and paste the corresponding complete file into each one. Use [WorkbookReader.txt](WorkbookReader.txt), [LibraryLookupEngine.txt](LibraryLookupEngine.txt), [ReportEngine.txt](ReportEngine.txt), and [DispatchRequest.txt](DispatchRequest.txt). Paste [MAIN_FIVE_PAGES.txt](MAIN_FIVE_PAGES.txt) into Main last. No split blocks are required.

## Before running
Download and extract API43_Full_Pages.zip. The same 14 runtime files are used by all options. If already installed from the previous Single Main package and hashes match, keep them.
If allowed by IT, open Windows PowerShell in the extracted folder and run .\Install-Runtime.ps1 to copy only missing files and verify all 14 hashes. To check an existing installation without copying, run .\Install-Runtime.ps1 -CheckOnly. The installer does not execute any runtime file. Never change execution policy to run these scripts.

Manual installation option. Press Win+R, enter %LOCALAPPDATA% and open SR_Universal then Runtime. Create those folders if missing. Copy the included v1.4.5-api4.3 folder from SR_Universal/Runtime here. The result must contain %LOCALAPPDATA%\SR_Universal\Runtime\v1.4.5-api4.3\WorkbookReader_BootJson.ps1 and 13 other files. If that version folder already exists, compare files first and add only missing files if existing hashes match. Do not overwrite mismatches or modify any Runs, Locks or ConfigReviews folders. Get IT approval where required for local PowerShell scripts. Do not bypass policy.

Use an authorized DEV environment with reviewed writes OFF and one worker. Keep credentials in the local UI. Resolve previous checkpoints with their original flow. Native PAD, Windows PowerShell 5.1 and live services have not been tested.

Offline checks do not confirm Windows designer acceptance. Keep credentials in the local interface only.
