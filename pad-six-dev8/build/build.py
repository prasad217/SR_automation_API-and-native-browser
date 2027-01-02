"""Create the embedded, six-page PAD distribution. No network or tenant access."""
import base64, hashlib, io, json, zipfile, re
from pathlib import Path
root=Path(__file__).resolve().parents[1]
src=root/'src'
read=lambda n:(src/n).read_text(encoding='utf-8-sig')
sha=lambda b:hashlib.sha256(b).hexdigest()
pins=json.loads((root/'build/base-pins.json').read_text())
engine=read('universal.js')+'\n'+read('runtime-bridge.js')
browser=read('browser-adapter.js')+'\n'+read('library-tail.js')
cache_id=sha((engine+browser+read('read-batch.js')).encode())
lib='function ExecuteScript() {\nif(!window.SRUniversal||window.SRUniversal.VERSION!=="1.5.1-dev8.2"||!window.SRBridge||window.__SRBuild!=="'+cache_id+'"){\n'+engine+'\nwindow.__SRBuild="'+cache_id+'";}\n'+browser
assets={}
manifest={}
def refresh(s):
 for n,old in pins.items():
  if old in s:
   assert n in assets,n
   s=s.replace(old,sha(assets[n]))
 return s
def output(file,b):
 p=root/file
 p.parent.mkdir(exist_ok=True)
 p.write_bytes(b)
 manifest[file]=sha(b)
for n in sorted(pins,key=lambda n:(2 if n=='LibraryLookupEngine_BootSyncJson.ps1' else int(n.endswith('.ps1') and n!='windows.ps1'),n)):
 s=lib if n=='LibraryLookupEngine.js' else read(n)
 if n=='windows.ps1':
  s=s.replace('__MONITOR_FUNCTIONS__',read('run-monitor.ps1')).replace('__RUN_MONITOR_HTML__',read('run-monitor.html')).replace('__APPROVE_RUN_HTML__',read('approve-run.html'))
 s=refresh(s.replace('__READ_GROUPS__',read('read-batch.js')).replace('__CACHE_ID__',cache_id))
 assets[n]=s.replace('\n','\r\n').encode('utf-8-sig' if n.endswith('.ps1') else 'utf-8')
 output('runtime/'+n,assets[n])
buf=io.BytesIO()
with zipfile.ZipFile(buf,'w') as z:
 for n in sorted(assets):
  i=zipfile.ZipInfo(n,(2026,12,31,0,0,0))
  i.create_system=0
  z.writestr(i,assets[n],compress_type=zipfile.ZIP_DEFLATED,compresslevel=9)
raw=buf.getvalue()
order=['WorkbookReader','LibraryLookupEngine','DispatchRequest','ReportEngine']
templates={p.stem:p.read_text() for p in (root/'build/templates').glob('*.template')}
# This PAD-only change leaves the pinned worker bundle byte-identical.
watch=(root/'build/wait-reply.ps1').read_text(encoding='ascii').rstrip()
assert watch.count('%')==2 and watch.count('%Mailbox%')==1
watch=watch.replace('\\','\\\\').replace("'","\\'").replace('"','\\"')
templates['RuntimeSetup']=templates['RuntimeSetup'].replace('@WAIT_REPLY@',watch)
# Stage contiguous blocks, with short PAD literals across page boundaries.
stages={n:'' for n in order+['Main']}
part=0
for pos in range(0,len(raw),16200):
 chunk=raw[pos:pos+16200]
 for j in range(0,len(chunk),5400):
  n='Main' if part<3 else order[0 if part<11 else 1 if part<16 else 2 if part<23 else 3]
  if not j:stages[n]+='        SET BundleOffset TO '+str(pos)+'\n'
  stages[n]+="        SET BundlePart TO $'''"+('%BundlePart%' if j else '')+base64.b64encode(chunk[j:j+5400]).decode()+"'''\n"
  if j+5400>=len(chunk):stages[n]+='        CALL RuntimeSetup\n'
  part+=1
for n in order+['RuntimeSetup','Main']:
 s=refresh(templates[n]).replace('1c49c2ebb413237757032c4edf9e42bd4490899a15f9a758a3e0a6eb2535a28b',sha(raw)).replace('Six51-1c49c2ebb413','Six51-'+sha(raw)[:12])
 s=s.replace('@STAGED@\n',stages.get(n,''))
 b=s.rstrip('\n').replace('\n','\r\n').encode('ascii')+b'\r\n'
 print(n,len(b))
 assert len(b)<64000
 output('pages/'+n+'.txt',b)
(root/'SHA256SUMS.json').write_text(json.dumps(manifest,indent=2,sort_keys=True)+'\n')
print('Bundle',len(raw),sha(raw))
