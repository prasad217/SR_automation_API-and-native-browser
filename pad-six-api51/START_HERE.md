# Config Automation Studio 5.1 DEV2

This six-page build is for fresh Analyze runs in an authorized test company. It uses a separate runtime folder, v1.5.1-dev2. Keep your previous flow for rollback. Do not mix its pages with these ones.

## Install in Power Automate Desktop

1. Extract the ZIP. Run Test-Readiness.ps1 in Windows PowerShell 5.1. It checks 20 packaged files and parses the PowerShell scripts.
2. Create a separate classic flow with Power Fx off. Add five global subflows named RuntimeSetup, WorkbookReader, LibraryLookupEngine, DispatchRequest and ReportEngine.
3. Use Copy-PAD-Page.ps1 or copy each full text file in pages into the corresponding empty canvas. Paste Main last. Confirm six subflows, 83 Main actions and no errors. Save the flow.
4. Keep one signed-in test company tab open in Google Chrome. Microsoft Power Automate must be enabled in that same profile. Run Main. The local selector should say DEV · Analyze only. Stop if it does not.
5. Load samples/PAD-Analyze.xlsx. Select Screening Questions, Screening Question Sets, Job-Specific Questions and Communication Templates. Check the exact test company banner or ID. The two supporting questions are referenced by the four inactive sets. Country values are examples. Real organization fields and available languages can differ.
6. Test Access Groups separately using the local API connection form. Verify the returned company before confirming. Never store a key in a workbook. An API-only run also needs PAD to control the local Chrome selector.
7. Review the dashboard. Keep run files private. A successful Analyze does not establish write access. No approval for a write is part of this release.

## Diagnostics

If Main line 61 fails, verify the Microsoft Power Automate extension in the profile holding the signed-in tab. Run Help > Troubleshooter > UI/Web automation. The previous exact URL test also failed, so a narrower URL alone did not fix it. This build prefers the installed Google Chrome executable for the selector. It cannot enable an extension or force a particular profile.

For API failures the form distinguishes missing company identity, HTTP 401, 403, 429, other HTTP statuses, and unusable responses. A generic credential error can still occur before a company read. No raw vendor error or credential is displayed by the diagnostic.

The selector service accepts connect, cancel and fresh Analyze only. The report handler rejects execution and write requests. The underlying engine contains write-capable code for synthetic tests. Do not run individual runtime files against a tenant. Application fields, job-specific sets, offer templates, resume, bulk jobs and record editing are excluded from this build.
