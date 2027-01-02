# DEV8.1 • RuntimeSetup reply lock fix

Two independent runs stopped at RuntimeSetup line 8 while opening the local worker reply. One detailed exception confirms a Windows sharing violation. It does not name the other process. The worker atomically replaces the same file that PAD polls. A transient sharing conflict during that exchange can terminate the previous flow. The earlier test reader already handled the exception and masked the difference in the shipped PAD action.

## Upgrade and recovery

1. Leave the failed run folders intact. Stop the original flow and verify it has stopped. Do not rerun an individual worker command or a failed Save.
2. If Create or Update was approved, check the run's dashboard, journal and checkpoint for write intents and receipts. Reconcile affected records through read-only checks before authorizing any further writes. An unread reply leaves the result uncertain. A new Analyze run alone does not establish whether the earlier operation saved.
3. For the DEV8.1 build with 205 actions in LibraryLookupEngine, replace only the RuntimeSetup action list with [RuntimeSetup.txt](pages/RuntimeSetup.txt). Expect 88 actions there and 580 overall. All five other pages and all 14 embedded assets are unchanged. For another version, install the complete six-page set in a separate classic flow.
4. Check for designer errors. Save and start Main in Analyze. For a question-only workbook with standard tabs and inline answers, select the question-only tab option. Keep it off for external answer tabs or alternate names. For timing, use the lowest available designer Run delay and record the value. [Microsoft describes the per-action delay](https://learn.microsoft.com/en-us/power-automate/desktop-flows/debugging-flow).

## What changes

Both reply reads have an [action-level retry](https://learn.microsoft.com/en-us/power-automate/desktop-flows/errors) of five retries at one-second intervals. No write, command submission or approval is inside the retry scope. After 12 fast polls returning WAIT, an embedded read-only check observes publication with delete sharing and checks the worker process. The checker returns a small status. PAD reads the actual result from disk. Look for a browser reference-resolution page or approval prompt during a long wait.

- WORKER_UNAVAILABLE means the recorded process could not be confirmed after a grace period. Check whether the worker exited or permissions blocked inspection.
- REPLY_UNREADABLE means a sustained file-access failure. A persistent lock can also exhaust PAD's first read retries before the checker starts.
- INVALID_REPLY or an unexpected WAIT means the reply changed or had an unexpected prefix. Inspect the saved checkpoint.
- WORKER_TIMEOUT means the checker reached 30 minutes. This guard does not cancel or replay an operation. Check for a pending prompt and verify worker state before recovery.

## Separate Create recording

At about 2 seconds the dashboard shows 621 seconds elapsed and 21 of 24 processed. The handoff estimate across six cycles is 239 seconds, with a peak near 127 seconds. Approval consumed about 99 seconds, workbook parsing 64 seconds and browser cycles about 13 seconds. Timers include nested intervals. These are partial-run measurements and cannot be summed. The two client errors came from different run folders than the video.

At 10–17 seconds the recording shows an ambiguous comma-separated answer list, missing Field Type values in job-specific rows 8–21, skipped set decisions and a 409 on the fresh duplicate check for job row 4. A lookup can return 409 locally when scope, results or timing are inconclusive. Keep the duplicate check enabled. The recording cannot identify the specific cause. Supply the intended field types and an explicit option delimiter, verify the target question in the correct scope, and resolve the set mappings before considering writes.

## Evidence

[Windows tests](results/reply-lock.log) reproduce sharing error 32 under 350 ms and 1,450 ms exclusive locks. The test reads the retry policy from the generated page and models the retries on Windows. It executes the extracted PowerShell checker for slow replies, a dead worker, a final reply after exit, invalid data and a persistent lock. [Installed parser output](results/grammar.log) covers PAD syntax. These tests do not execute the desktop designer or validate a live tenant. No end-to-end speedup is claimed.
