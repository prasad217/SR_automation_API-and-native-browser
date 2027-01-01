from pathlib import Path
import zipfile,json,hashlib
root=Path(__file__).resolve().parents[1]
name='Config_Automation_API5_1_DEV2_Analyze'
out=root.parent.parent/(name+'.zip')
files=[p for p in root.iterdir() if p.name in ['Test-Readiness.ps1','Copy-PAD-Page.ps1','START_HERE.md','VALIDATION.md','package-lock.json','package.json','SHA256SUMS.json']]
for d in ('build','pages','runtime','src','samples','tests'):
 files.extend(p for p in (root/d).rglob('*') if p.is_file() and '__pycache__' not in p.parts)
files.extend(root/'results'/n for n in ('pages.json','acceptance.json'))
with zipfile.ZipFile(out,'w',zipfile.ZIP_DEFLATED,compresslevel=9) as z:
 for p in sorted(files):
  data=p.read_bytes()
  assert (b'DCRA'+b'5-') not in data and str(Path.home()).encode() not in data,p
  z.writestr(name+'/'+p.relative_to(root).as_posix(),data)
with zipfile.ZipFile(out) as z:
 assert z.testzip() is None
 for p,h in json.loads(z.read(name+'/SHA256SUMS.json')).items():
  assert hashlib.sha256(z.read(name+'/'+p)).hexdigest()==h
 print(len(z.namelist()),out.stat().st_size,hashlib.sha256(out.read_bytes()).hexdigest())
