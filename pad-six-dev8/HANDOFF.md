# DEV8.1 • PAD transfer results

For a new install use all six pages from this folder together, with Power Fx off. Start with the 3 question modules in Analyze. Keep older flows and run checkpoints separate. The local selector still says DEV8. The runtime folder for this build ends in v1.5.1-dev8.1.

| Paste Main last | Expected actions |
|---|---:|
| RuntimeSetup | 88 |
| WorkbookReader | 38 |
| LibraryLookupEngine | 205 |
| DispatchRequest | 113 |
| ReportEngine | 45 |
| Main | 91 |
| **Total** | **580** |

## Windows reply lock fix

For an existing DEV8.1 installation with 205 actions in LibraryLookupEngine, replace only RuntimeSetup. The embedded runtime is byte-identical. See [the reply lock fix and recovery notes](REPLY_FIX.md).

## Reported DEV7 run of 689 seconds

The photographed DEV7 run read 51 sheets. It held 24 records for review, including 2 screening questions, 18 job-specific questions and 4 screening sets. There were no verified saves. The journal photos show 49 consecutive upload operations in the first cycle alone, about 4–5 seconds apart. Most recorded worker calls took just tens of milliseconds. Across all three cycles the visible spans from first to last upload or return within each group cover roughly seven minutes. This includes the browser, designer, file exchange and scheduling. The photos cannot separate those costs. Browser cycles took another 58 seconds, including one 50-second set read. Packet preparation totaled 48 seconds, including Excel import. These are overlapping measurements.

The original DEV8 grouped some remote lookups but still called the local worker once per transfer chunk. DEV8.1 retains gzip, the 65,536-character input and 12,000-character output limits per browser action, and the existing approval and verification paths. One worker response supplies up to eight ordered upload scripts. PAD groups up to eight return pieces, and the receiver checks every boundary before appending. Standalone mode flushes every return piece to keep script arguments small. Browser calls still occur per piece. The Guard 2 check also rejects nonstandard HTTPS ports and hidden tenant text.

## Measured locally

Synthetic replay used the visible chunk counts, randomized data and a Windows PowerShell 5.1 worker polled every 50 ms. This measures a local exchange loop with generated JavaScript in Node. No native designer delay or SmartRecruiters network time was simulated.

| Cycle | Input / output chunks | Original DEV8 worker calls | DEV8.1 worker calls |
|---|---:|---:|---:|
| 1 | 49 / 14 | 63 | 9 |
| 2 | 2 / 20 | 22 | 4 |
| 3 | 2 / 20 | 22 | 4 |
| Total | 53 / 54 | 107 | 17 |

One replay took 15.208 seconds before and 3.553 seconds after, with exact byte equality both ways. The 84% reduction applies to transfer worker calls. The 689-second run has no new native timing yet.

- A second integration test used a synthetic workbook with 3.12 million additional header characters and a padded compressed response. It exercised the local selector, Excel parser, packet builder, 50 uploads, 20 downloads, checkpoint and completed dashboard in both worker and standalone modes. One planned record, zero writes. The test supplies synthetic remote responses.
- Before this page-only fix, Windows tests passed 535 core cases and 25 mock scenarios across five modules. The 25 included five creates, five same-ID updates and zero repeat writes. Counts across suites can overlap.
- The installed Microsoft PAD language parser 2.75.152.26342 accepted 580 statements and rejected a malformed SET. The separate clipboard checks validated metadata, stage order and 14 embedded files. These checks do not resolve every installed action or simulate the designer.
- The tenant guard passed 81 simulation cases and 25 local headless Chrome cases. Native import, extension attachment, real authentication, live saves and end-to-end time remain unverified.

## Reproduce on the test machine

1. In a separate classic flow, import all six pages. Use the smallest designer Run delay available for timing. [Microsoft documents the per-action delay](https://learn.microsoft.com/en-us/power-automate/desktop-flows/debugging-flow). Record the setting and keep it fixed for comparisons.
2. Choose Screening Questions, Job Specific Questions and Screening Question Sets. For standard tabs with inline answers, enable **Read only selected question tabs**. Leave it off if separate answer sheets, alternate names or extra tables are required. The full reader intentionally keeps unknown tabs for mixed workbooks.
3. Confirm the actual Field Type on each job row. Missing types remain held. Blank eligible categories use Custom. Enable the comma option only when commas separate options and never appear inside labels. Review the proposed options and every held set assignment.
4. Run Analyze. Check dashboard.html, timing.html and performance.json in the run folder. For a local breakdown run `./Measure-Handoff.ps1 -Journal 'path-to-run\journal.jsonl'`. The script emits counts and timings only. It excludes gaps across different worker operations. A zero call count can mean standalone mode. Handoff estimates overlap worker intervals. Keep raw journals and workbooks private.

Developers can reproduce the tests using `python tests/offline.py`, `node tests/handoff.cjs`, `python tests/large-transfer.py` and `./tests/handoff-checks.ps1`. Set SR_TEST_PWSH to powershell.exe on Windows. Pass the original DEV8 folder to handoff.cjs for a baseline. The optional installed-parser.ps1 accepts the signed PAD dotnet installation directory. See results for this build's logs.
