# Windows validation of API 5.1 DEV2

The supplied DEV1 archive rebuilt with all 20 original page and runtime checksums matching. DEV2 keeps its planner and grouped reads and adopts the prior three-part staging approach. Five global subflows and Main share a single package identity. The original archive and 4.4 build remain separate.

| Check | Observed |
|---|---|
| RuntimeSetup staging calls | 28 in DEV1, 9 in DEV2 |
| Cold setup in isolated Windows PowerShell processes | 24.94 seconds |
| Warm verification | 2.03 seconds |
| Installed files | 14 byte-for-byte matches, changed file rejected |
| Regression and boundary tests | 513 and 8 passed |
| Synthetic acceptance | 15 scenarios completed, including conflicting saves, lost response, reload and duplicate handling |
| Synthetic Analyze, two questions and four sets | 4 mock reads, zero writes, 6 ready |
| Sample through Windows workbook reader | 10 rows across 5 sheets, macros off |
| Sample browser planner | 8 ready with synthetic matching country values and English template support |
| Selector guard | Rejected Create, Update, resume, excluded modules and bulk actions |
| Mock connection diagnostics | 401, 403, 429, 503, missing identity and unusable response checked |

The two access groups were parsed. Live group inventory and authorization are unverified. The embedded engine tests simulate writes in memory and do not grant the PAD selector write access. Timing excludes Designer startup, operator time, browser attachment and network latency. No live 5.1 Designer run or tenant write was performed. The existing Chrome extension failure and API connection failure remain open until tested in the signed-in profile.

## Reproduce locally

Use Node 22, Python 3.10 or newer with PYTHONUTF8=1, and Windows PowerShell 5.1. Node dependencies are for tests only. Run from the extracted folder.

~~~powershell
$env:PYTHONUTF8='1'
npm.cmd ci --ignore-scripts
python build/build.py
npm.cmd test
.\Test-Readiness.ps1
.\tests\guard51.ps1
node tests/selector51.cjs
python tests/setup51.py
~~~

The regression suite uses a loopback synthetic server. The setup test uses a temporary LocalAppData directory. Test output is local. The distribution omits node_modules, machine-specific logs and tenant data.
