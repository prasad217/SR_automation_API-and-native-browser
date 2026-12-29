# API4.1 validation
Based on commit 83dbafb8456155f26fa812e98cb07e648df0bfc7 and the supplied API4 archive. All 171 source manifest entries matched. Historical API4 test reports refer to the incoming build.

On macOS, 601 checks passed. These comprise 513 Node/DOM and local integration tests, 7 transport tests, 8 PAD structure tests, 8 inventory checks, 20 configuration checks, 4 runspace checks and 41 bulk checks including stress. Embedded runtime, source and page hashes passed separately. The PowerShell reader processed the included synthetic workbook, and preview against empty mock inventories returned seven pending steps, including one generated activation, with no sends.

The 1,000-record department test completed 1,000 verified mock writes in 276.24 seconds, maximum three per wave. It exercises the journal and readback. The worker overlap test uses a separate native pool with local stubs. Neither measures live service performance. The same-machine sequential preview comparison measured 2,358 ms for the supplied build and 1,055 ms for API4.1 with two reads and zero writes each. This is one comparison during a concurrent stress run. The stress suite itself measured 634 ms for preview.

Use the test commands in API4_TEST_RESULTS.md with build_api4.py and package_api4.py. Additional cases cover duplicate labels within an inventory, index isolation, stale checkpoint ownership, partial wave results and successful completion by the new owner. UI tests exercise approval while filtering and intermediate response updates.

Pending acceptance includes actual PAD import, Windows PowerShell 5.1, Windows credential protection, authorized browser actions and live SmartRecruiters writes. Use only an authorized DEV tenant for initial read-only validation.
