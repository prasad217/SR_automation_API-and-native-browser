# Config Automation Studio 5.1 DEV8.1

[Download the complete ZIP](Config_Automation_5_1_DEV8_1.zip) · [Install all six PAD pages](pad-six-dev8/START_HERE.md) · [Open the pages](pad-six-dev8/pages) · [Review timings and tests](pad-six-dev8/HANDOFF.md)

**Existing DEV8.1 users with 205 LibraryLookupEngine actions only need to replace [RuntimeSetup](pad-six-dev8/pages/RuntimeSetup.txt). Expect 88 actions in RuntimeSetup.** Read [the recovery notes](pad-six-dev8/REPLY_FIX.md) before restarting any approved work. The file-sharing error affects the local reply read. Only reads are retried. [Windows lock tests](pad-six-dev8/results/reply-lock.log) reproduce error 32.

**New flow** Keep the original flow for rollback. In a separate classic sequence flow, create all five global subflows before pasting. Paste Main last. Expect 580 total actions, including 205 in LibraryLookupEngine. The selector displays DEV8. The runtime uses v1.5.1-dev8.1.

Start with Analyze on a test tenant. For the three question modules with inline answers and standard tabs, select the question-only worksheet option. Review missing Field Type values and comma-separated dropdown answers. The [capability table](pad-six-dev8/START_HERE.md) lists the remaining write limitations.

In a local replay of the photographed DEV7 chunk counts, the revised DEV8 worker used 17 transfer calls in place of 107. The browser still handles each chunk. The [test log](pad-six-dev8/results/windows.log) covers simulated services. The [installed grammar check](pad-six-dev8/results/grammar.log) and [large workbook integration](pad-six-dev8/results/large.log) passed. Native designer import, live tenant operation and actual end-to-end timing are still pending.

ZIP SHA-256 `435562525907d2601dc080f68bffccfd39d7639b4903d7a3ca957d9a68f85983`

## Previous build

[DEV7 Guard 2](pad-six-dev7/START_HERE.md) · [Windows verification](DEV7_WINDOWS.md)
