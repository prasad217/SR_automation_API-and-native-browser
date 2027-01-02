from pathlib import Path
import os,subprocess,json,tempfile,time,hashlib
from pad_text import literals
root=Path(__file__).resolve().parents[1]
def page(n):return (root/'pages'/(n+'.txt')).read_text()
scripts=[v for _,_,v in literals(page('RuntimeSetup')) if v.startswith('try{')]
assert len(scripts)==3
with tempfile.TemporaryDirectory() as temp:
 env=dict(os.environ,LOCALAPPDATA=temp)
 def run(i,expected,**params):
  s=scripts[i]
  for k,v in params.items():s=s.replace('%Bundle'+k+'%',str(v))
  file=Path(temp)/'stage.ps1'
  file.write_text(s,encoding='utf-8-sig')
  obj=json.loads(subprocess.check_output([os.environ.get('SR_TEST_PWSH','powershell.exe' if os.name=='nt' else 'pwsh'),'-NoProfile','-NonInteractive','-File',str(file)],env=env))
  assert obj['status']==expected,obj
  return obj
 start=time.monotonic()
 token=run(0,'PREPARE')['token']
 calls=0
 for n in ['Main','WorkbookReader','LibraryLookupEngine','DispatchRequest','ReportEngine']:
  for line in page(n).splitlines():
   line=line.strip()
   if line.startswith('SET BundleOffset TO '):offset=int(line.split()[-1]);part=''
   elif line.startswith('SET BundlePart TO '):part+=line.split(chr(39)*3)[1].removeprefix('%BundlePart%')
   elif line=='CALL RuntimeSetup' and lastline.startswith('SET BundlePart TO '):
    run(1,'STAGED',Token=token,Offset=offset,Part=part)
    calls+=1;part=''
   lastline=line
 run(2,'READY',Token=token)
 cold=time.monotonic()-start
 start=time.monotonic();run(0,'READY');warm=time.monotonic()-start
 dest=Path(temp)/'SR_Universal/Runtime/v1.5.1-dev8.2'
 assert calls==(sum(1 for n in ["Main","WorkbookReader","LibraryLookupEngine","DispatchRequest","ReportEngine"] for l in page(n).splitlines() if l.strip().startswith("SET BundleOffset TO "))) and len(list(dest.iterdir()))==14
 for p in dest.iterdir():assert p.read_bytes()==(root/'runtime'/p.name).read_bytes()
 (dest/'windows.ps1').write_bytes(b'test conflict')
 run(0,'ERROR')
 print('PASS 14 files, %d stages, conflict rejected. Cold %.2fs, warm %.2fs'%(calls,cold,warm))