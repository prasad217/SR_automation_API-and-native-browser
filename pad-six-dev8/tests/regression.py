from pathlib import Path
import subprocess,tempfile,shutil,sys,os
base=Path(__file__).resolve().parent
repo=base.parent
os.environ.setdefault('NODE_PATH',str(repo/'node_modules'))
for label,core in [('api51',repo/'runtime')]:
 with tempfile.TemporaryDirectory() as td:
  p=Path(td);src=p/'src';src.mkdir();(p/'results').mkdir();(p/'tests').mkdir()
  s=(core/'LibraryLookupEngine.js').read_text()
  (src/'universal.js').write_text(s[s.index('/* SR Universal'):s.index('/* Small PAD')])
  (src/'runtime-bridge.js').write_text(s[s.index('/* Small PAD'):s.index('window.__SRBuild="')])
  (src/'browser-adapter.js').write_text(s[s.index('/* PAD adapter:'):s.rindex('function decode(s)')])
  # The revised-scope test inspects the standalone planner module, not the later public transport.
  ps=(core/'windows.ps1').read_text(encoding='utf-8-sig')
  marker='# Public API adapter for the existing PAD checkpoint dispatcher.'
  assert ps.count(marker)==1
  (src/'windows.ps1').write_text(ps[:ps.index(marker)])
  for n in ['dashboard.html','operation-selector.html']:shutil.copy(core/n,src/n)
  for n in ('synthetic-server.cjs','compact-runner.cjs'):shutil.copy(repo/'tests'/n,p/'tests'/n)
  shutil.copy(repo/'src/read-only-diagnostics.js',src/'read-only-diagnostics.js')
  for case in (repo/'tests').glob('*.test.cjs'):
   if case.stem.split('.')[0] not in ('bulk-local','worker-lock'):shutil.copy(case,p/'tests'/case.name)
  run=subprocess.run(['node','--test','--test-reporter=tap',*sorted(str(n.relative_to(p)) for n in (p/'tests').glob('*.test.cjs'))],cwd=p,capture_output=True,text=True)
  print(label,run.returncode,run.stdout[-160:],run.stderr[:250])
  (repo/'results/regression.tap').write_text(run.stdout.replace(td,'<fixture>').replace(str(Path(td).parent),'<temp>'))
  assert run.returncode==0