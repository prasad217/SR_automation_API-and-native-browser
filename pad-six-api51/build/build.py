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
lib='function ExecuteScript() {\nif(!window.SRUniversal||window.SRUniversal.VERSION!=="1.5.1-dev2"||!window.SRBridge||window.__SRBuild!=="'+cache_id+'"){\n'+engine+'\nwindow.__SRBuild="'+cache_id+'";}\n'+browser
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
for n in sorted(pins,key=lambda n:(n.endswith('.ps1') and n!='windows.ps1',n)):
 s=lib if n=='LibraryLookupEngine.js' else read(n)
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
limit=(len(raw)*1.36+sum(len(templates[n]) for n in order))/4
pos=0
part=0
for name in order+['RuntimeSetup','Main']:
 s=refresh(templates[name]).replace('Six01-3ed330e31874','Six51-'+sha(raw)[:12]).replace('v1.4.5-api4.3-fast2','v1.5.1-dev2').replace('f5c022da65dcbc3b81598c3417af4bd90586b39b38f5090baa6acfa3a54fa72c',sha(raw))
 if name in order:
  end=len(raw) if name==order[-1] else pos+round((limit-len(s))/1.36)
  stage=''
  while pos<end:
   chunk=raw[pos:pos+5400]
   assert chunk
   # Preserve individual PAD literal sizes. Only send every third part to PowerShell.
   # 5400 bytes is a multiple of 3, so only the final part can contain padding.
   if part%3==0:
    stage+=f"        SET BundleOffset TO {pos}\n"
   prefix='%BundlePart%' if part%3 else ''
   stage+="        SET BundlePart TO $'''"+prefix+base64.b64encode(chunk).decode()+"'''\n"
   pos+=len(chunk)
   part+=1
   if part%3==0 or pos==len(raw):
    stage+="        CALL RuntimeSetup\n"
  s=s.replace('@STAGED@\n',stage)
 assert '@STAGED@' not in s
 output('pages/'+name+'.txt',s.rstrip('\n').replace('\n','\r\n').encode('ascii')+b'\r\n')
assert pos==len(raw)
(root/'SHA256SUMS.json').write_bytes((json.dumps(manifest,indent=2,sort_keys=True)+'\n').encode())
print('Bundle',len(raw),sha(raw))

