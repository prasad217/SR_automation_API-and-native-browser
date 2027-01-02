# DEV8.1 validation

[Current measurements, acceptance status and test procedure](HANDOFF.md) ? [Windows baseline log](results/windows.log) ? [Transfer integration](results/large.log)

[Windows reply lock regression](results/reply-lock.log) ? [Installed PAD grammar check](results/grammar.log)

## Workload comparison

Source in tests/workload8.cjs. The two modes use the same code with controlled grouping of fresh question lookups turned off or on. Each run uses a synthetic library of 1,000 questions, two new screening definitions and four inactive sets with 20 assignments each. The comparison checks the same method, request tag and write sequence. No wall-clock prediction is made.

| Valid job questions | Cycles before / after | Separate dispatches before / after | Logical requests in each | Verified mock creations in each |
|---|---|---|---|---|
| 8 | 48 / 30 | 32 / 14 | 67 | 14 |
| 18 | 88 / 50 | 62 / 24 | 107 | 24 |

A browser cycle can now do multiple permitted lookups. Each save still has a separate write, and verification still runs. The 37.5% cycle reduction in the first row applies to eligible writes. The blocked run never reached that work. For a large workbook with standard question tabs and inline answers, try the optional question-only sheet filter. In the synthetic workbook filter test, the number of sheets processed fell from 51 to 2. Leave it off when separate answer or supporting tabs are needed.


See results/regression.tap for the 535 core tests. Communication Template Update remains experimental. No live configuration changes were made.
