# API4.3 buffered transfer candidate

Use MAIN_BUFFERED_TEST.txt in a fresh classic flow with Power Fx disabled. Paste only this one page. Use Analyze with an authorized test environment and one workbook. Avoid concurrent runs and resolve any prior pending writes in their original flow. Keep the existing MAIN_EMBEDDED.txt as the fallback.

The two receive loops keep 12,000-character browser reads and group up to four chunks per PowerShell action. The existing append scripts still validate each chunk in order. The embedded runtime, browser guard, approval and duplicate rules are unchanged. No changes to mixed-company ID matching or full inventory discovery. If PAD rejects the larger script input, stop and retain the previous flow.

Offline structure and payload checks passed, including 18 browser and batching simulations. These simulations did not execute Windows PAD or PowerShell. Native acceptance and end-to-end timings remain outstanding.
