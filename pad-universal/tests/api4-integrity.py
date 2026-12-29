from pathlib import Path as P
import json,hashlib,zipfile,re
root=P(__file__).resolve().parents[1]
runtime=root/'runtime'
bundle=root/'native-action-match/bundled-startup'
pages=root/'native-action-match/pages'
pins=json.loads((runtime/'SHA256SUMS.json').read_text())
assert len(pins)==5 and len(list(pages.glob('*.txt')))==5
digest=lambda b:hashlib.sha256(b).hexdigest()
manifest=json.loads((bundle/'bundled-manifest.json').read_text())
assert digest((bundle/'embedded-runtime.zip').read_bytes())==manifest['archiveSha256']
with zipfile.ZipFile(bundle/'embedded-runtime.zip') as z:
 for n,h in pins.items():
  assert z.read(n)==(runtime/n).read_bytes() and digest(z.read(n))==h
for name in ['windows.ps1','public-api.ps1','configuration.ps1','bulk.ps1','public-bootstrap.ps1']:
 assert (root/'src'/name).read_text() in (runtime/'windows.ps1').read_text()
assert (root/'src/universal.js').read_text() in (runtime/'LibraryLookupEngine.js').read_text()
assert (root/'src/operation-selector.html').read_bytes()==(runtime/'operation-selector.html').read_bytes()
assert (pages/'WorkbookReader.txt').read_bytes()==(bundle/'WorkbookReader.txt').read_bytes()
for p in pages.glob('*.txt'):
 if p.name=='MAIN.txt':continue
 data=p.read_text()
 assert 'v1.4.3-api4.1' in data and 'v1.4.1-api3' not in data and pins['windows.ps1'] in data and 'v1.4.0-api' not in data
assert manifest['archiveSha256'] in (pages/'WorkbookReader.txt').read_text()
print('Runtime, source, ZIP and PAD pins match')
