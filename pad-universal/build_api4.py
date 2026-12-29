from pathlib import Path as P
import json,hashlib,subprocess,sys,shutil,re
src=P('src');run=P('runtime');native=P('native-action-match');bundle=native/'bundled-startup'
digest=lambda v:hashlib.sha256(v).hexdigest()
pins=run/'SHA256SUMS.json';old=json.loads(pins.read_text())
p=run/'windows.ps1';s=p.read_text();marker='# Only documented paths'
start=s.index('function New-SRPublicCredential')
s=(src/'windows.ps1').read_text()+'\n'+(src/'public-api.ps1').read_text()+'\n'+(src/'configuration.ps1').read_text()+'\n'+(src/'bulk.ps1').read_text()+'\n'+(src/'public-bootstrap.ps1').read_text()
p.write_text(s)
shutil.copy(src/'operation-selector.html',run)
p=run/'LibraryLookupEngine.js';s=p.read_text()
start=s.index('/* SR Universal runtime.')
end=s.index('/* Small PAD packets',start)
data=(src/'universal.js').read_text()
s=s[:start]+data+'\n'+s[end:]
s=s.replace(re.search(r'__SRBuild!=="([a-f0-9]+)"',s)[1],digest(data.encode()))
p.write_text(s)
new={k:digest((run/k).read_bytes()) for k in old}
pins.write_text(json.dumps(new,indent=2)+'\n')
for p in [*native.rglob('*.txt'),*native.rglob('*.py')]:
 b=p.read_bytes().replace(b'v1.4.0-api2',b'v1.4.3-api4.1').replace(b'v1.4.1-api3',b'v1.4.3-api4.1')
 for k in old:b=b.replace(old[k].encode(),new[k].encode())
 p.write_bytes(b)
subprocess.run([sys.executable,str(bundle/'build_no_manual_runtime.py')],check=True)
shutil.copy(bundle/'WorkbookReader.txt',native/'pages')
