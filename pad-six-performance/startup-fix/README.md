> Historical only. Use all six matching files in ../pages for the current build. This replacement targets eba63f5 only.

# API 4.4 faster first launch (optional RuntimeSetup replacement)

This replacement is for the existing six global subflows in ../pages only. Stop any flow that is still in runtime setup, then replace the entire RuntimeSetup subflow using GitHub Copy raw file. Keep Main, WorkbookReader, LibraryLookupEngine, DispatchRequest and ReportEngine unchanged. Start Main. No ZIP download or manual install is needed. Existing valid runtime files are reused; mismatched files are still rejected.

The original first launch used 26 separate stage PowerShell calls for the embedded archive. This candidate queues three fragments per stage call (last group has two), preserving each fragment's offset and checking it before writing. There are nine stage calls, one inspection, one final verification, and the selector launch. The complete original archive SHA-256 and all fourteen runtime SHA-256 values are unchanged. The selector and execution logic are unchanged. Warm startup already skips staging.

Offline checks: existing 10 missing/swapped subflow scenarios and 9 simulated PAD control-flow scenarios passed, including cold and warm startup, selector cancellation, empty output, mismatch and timeout. Extracted simulated archive matches the original byte-for-byte; all 14 member hashes match. The generated stage script stays below 24,000 characters with the three largest fragments and the pasteable page is ASCII-compatible CRLF. Actual PowerShell execution and Windows PAD import were not available for this change.

If the highlighted action is WorkbookReader Run PowerShell script, the runtime stage has already finished. Check the Chrome windows for the Config Automation Studio loopback selector. This replacement does not change the selector-launch code. No SmartRecruiters writes happen during runtime setup or before plan approval.
