from pathlib import Path as P
import hashlib,json,zipfile,re
files=[p for p in P('.').rglob('*') if p.is_file() and p.parts[0] in ('src','runtime','native-action-match','docs','tests','results','README.md','START_HERE.md','package.json','build_api3.py','package_api3.py') and not any(x in p.parts for x in ('__pycache__','node_modules','simplified-selector')) and p.name not in ('.DS_Store','benchmark.json','question-set-mixed-batch.json','independent-review-matrix.json') and p.suffix not in ('.pyc','.har','.xlsx','.xlsm','.dpapi','.log')]
pins={}
for p in sorted(files):
 b=p.read_bytes()
 if re.search(rb'gh[pousr]_[a-zA-Z0-9]{25,}|github[_]pat_|AKIA[A-Z0-9]{16}|-----BEGIN [A-Z ]+PRIVATE KEY-----|Bearer [a-zA-Z0-9_.-]{50,}|/Users/[a-zA-Z0-9_-]+/|[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}',b):raise ValueError(str(p))
 pins[p.as_posix()]=hashlib.sha256(b).hexdigest()
manifest=P('SHA256SUMS.json');manifest.write_text(json.dumps(pins,indent=2)+'\n')
package=P('../Config_Automation_API3.zip')
with zipfile.ZipFile(package,'w',zipfile.ZIP_DEFLATED) as z:
 for p in [*files,manifest]:z.write(p,'pad-universal/'+p.as_posix())
with zipfile.ZipFile(package) as z:
 assert z.testzip() is None
 for k,h in pins.items():assert hashlib.sha256(z.read('pad-universal/'+k)).hexdigest()==h
print(package.resolve(),len(files),hashlib.sha256(package.read_bytes()).hexdigest())
