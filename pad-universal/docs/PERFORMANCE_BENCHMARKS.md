# Local resolution benchmarks
Final measurement, seven timed repetitions after two warmups. Each run used 1,000 assignments and 1,000 workbook master entries. Duplicate cases added 1,000 same-name distractors. Timings exclude network, PAD, Excel loading and operators.

| Version | Unique median ms | Duplicates median ms | Duplicate prompts |
|---|---:|---:|---:|
| API1 | 4.81 | 668.82 | 1000 |
| API2 | 5.08 | 563.62 | 1000 |
| API3 | 8.26 | 12.34 | 0 |

API3 bound 1,000 expected IDs in both cases. Unique matching adds overhead. Repeat using node tests/api3-benchmark.cjs PATH_TO_API1 PATH_TO_API2 . with each path pointing at its pad-universal directory. Raw results in results/benchmark-final.json. No measured claim for tenant execution.
