# Config Automation Studio 5.1 DEV8.2

[Download DEV8.2](Config_Automation_5_1_DEV8_2.zip) · [Install the six PAD pages](pad-six-dev8/START_HERE.md#install) · [Mixed runs and quiet approvals](pad-six-dev8/MIXED_RUN.md) · [Validation](pad-six-dev8/VALIDATION.md)

Install all six matching pages in a separate classic flow with Power Fx off. Create all five global subflows first and paste Main last. Expect 583 actions in total, including 48 in ReportEngine. The selector displays DEV8. The runtime uses v1.5.1-dev8.2. Keep older checkpoints with their original flows.

Start with Analyze on a test tenant. When API and browser identifiers differ, a read-only company check must confirm the exact browser ID. If access is unavailable, check permissions or run the API and browser selections separately.

Follow **run.html** for progress and timing. The tab shows **Action needed** for workbook choices and plan reviews. Review decisions expire after 15 minutes. No PAD message box is needed. Create and Update can make real changes after approval.

The [Windows suite](pad-six-dev8/results/windows.log) uses simulated services. The [PAD grammar check](pad-six-dev8/results/grammar.log), [large transfers](pad-six-dev8/results/large.log) and [reply lock recovery](pad-six-dev8/results/reply-lock.log) passed. Native flow execution, live tenant permissions and real-world timings remain unverified.

ZIP SHA-256 `311de48ef94a8b7094b3719243564196d88cd4caab8acc4377922aba1eae86e0`

[Previous DEV8.1 ZIP](Config_Automation_5_1_DEV8_1.zip) · [DEV7 Guard 2](pad-six-dev7/START_HERE.md) · [DEV7 tests](DEV7_WINDOWS.md)
