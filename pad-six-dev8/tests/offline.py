"""Run all offline gates. No live tenant or API credentials are required."""
from pathlib import Path
import os, subprocess, sys, shutil, tempfile
root=Path(__file__).resolve().parents[1]
ps=shutil.which(os.getenv("SR_TEST_PWSH") or ("powershell.exe" if os.name=="nt" else "pwsh"))
if not ps: raise SystemExit('Set SR_TEST_PWSH to a PowerShell executable.')
with tempfile.TemporaryDirectory(prefix="sr-local-") as folder:
 env=dict(os.environ,SR_TEST_PWSH=ps,LOCALAPPDATA=folder,POWERSHELL_TELEMETRY_OPTOUT="1",PYTHONUTF8="1")
 env.setdefault('NODE_PATH',str(root/'node_modules'))
 def run(*args):
  print('Running',Path(args[0]).name,*args[1:],flush=True)
  subprocess.run(args,cwd=root,env=env,check=True,timeout=420)
 shell=[ps,'-NoProfile','-NonInteractive']
 run(*shell,'-Command','$PSVersionTable.PSVersion.ToString()')
 run('node','--version')
 run(sys.executable,'tests/pages.py')
 if os.name=='nt':run(*shell,'-File','tests/reply-lock.ps1')
 run(sys.executable,'tests/browser_guard.py')
 run(*shell,'-File','Test-Readiness.ps1')
 for f in ['configuration','inventory','public-api','bulk-workers','bulk','bulk-workbook','idle-owner','template4','segments','properties','recovery7','studio']:
  run(*shell,'-File','tests/'+f+'.ps1')
 run(sys.executable,'tests/setup51.py')
 env['SR_DISABLE_WORKER']='1';run('node','tests/host4.cjs')
 env.pop('SR_DISABLE_WORKER');env['SR_TEST_WORKER']='1';run('node','tests/host4.cjs');env.pop('SR_TEST_WORKER')
 if os.name=='nt':run('node','tests/mixed-identity.cjs')
 run('node','tests/application-selector.cjs')
 run('node','--test','tests/boundaries.cjs','tests/worker-lock.test.cjs','tests/bulk-local.test.cjs')
 run(sys.executable,'tests/regression.py')
 for name in ['accept','selector51','mixed','selector8','company-workbook','company-volume','offline-checker','workload8']:
  run('node','tests/'+name+'.cjs')
 run(sys.executable,'tests/samples.py')
 run('node','tests/performance5.cjs')
 run('node','tests/questions.cjs')
 run('node','tests/followup.cjs')
 env['SR_DISABLE_WORKER']='1'
 if os.name=='nt':
  run('node','tests/roundtrip.cjs')
 else:
  run('node','tests/roundtrip.cjs','screening_questions','job_specific_questions','question_sets')
  print('Windows DPAPI not available. Running the remaining scenarios with an isolated synthetic credential store.',flush=True)
  run(sys.executable,'tests/portable.py')
 print('All offline suites completed successfully.')
