from pathlib import Path as P
import json,hashlib,zipfile,re
root=P('.')
roots={'src','runtime','native-action-match','docs','tests'}
files=[]
for p in root.rglob('*'):
 if not p.is_file():continue
 if p.as_posix()=='examples/API_Bulk_Sample.xlsx':files.append(p);continue
 if p.parts[0] not in roots and p.as_posix() not in ('README.md','START_HERE.md','package.json','build_api4.py','package_api4.py','results/api4-validation.json','results/api41-validation.json'):continue
 if any(x in p.parts for x in ('__pycache__','node_modules','simplified-selector','direct-selector')):continue
 if p.suffix.lower() in ('.pyc','.har','.xlsx','.xlsm','.dpapi','.log','.pem','.key'):continue
 if p.name.startswith('.') or p.name=='api3-integrity.py':continue
 files.append(p)
pins={}
for p in sorted(files):
 b=p.read_bytes()
 if re.search(rb'gh[pousr]_[a-zA-Z0-9]{25,}|github[_]pat_|AKIA[A-Z0-9]{16}|-----BEGIN [A-Z ]+PRIVATE KEY-----|Bearer [a-zA-Z0-9_.-]{50,}|/Users/[a-zA-Z0-9_-]+/',b):raise ValueError('Review possible credential/path: '+str(p))
 pins[p.as_posix()]=hashlib.sha256(b).hexdigest()
manifest=P('SHA256SUMS.json');manifest.write_text(json.dumps(pins,indent=2)+'\n')
out=P('../Config_Automation_API4_1.zip')
with zipfile.ZipFile(out,'w',zipfile.ZIP_DEFLATED,compresslevel=9) as z:
 for p in [*files,manifest]:z.write(p,'pad-universal/'+p.as_posix())
with zipfile.ZipFile(out) as z:
 assert z.testzip() is None
 for k,h in pins.items():assert hashlib.sha256(z.read('pad-universal/'+k)).hexdigest()==h
 assert sum(n.startswith('pad-universal/native-action-match/pages/') for n in z.namelist())==5
print(out.resolve(),len(files)+1,'files',out.stat().st_size,'bytes',hashlib.sha256(out.read_bytes()).hexdigest())
