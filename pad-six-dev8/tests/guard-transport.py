"""Run the actual PAD guard literals and PowerShell encoder with synthetic inputs."""
from pathlib import Path
import base64, json, os, re, subprocess, sys, tempfile
from pad_text import literals
root=Path(__file__).resolve().parents[1]
page=(root/'pages/LibraryLookupEngine.txt').read_text(encoding='ascii')
def action(name):
 matches=[text for a,b,text in literals(page) if page[:a].endswith('SET '+name+' TO ')]
 assert len(matches)==1
 return matches[0]
ps=next(s for a,b,s in literals(page) if '$identity=ConvertTo-Json' in s)
guard=action('VerifyBrowser')
probe=action('GuardProbeScript')
assert 'Variables.ConvertJsonToCustomObject Json: PowershellOutput CustomObject=> BrowserIdentity' in page
assert "SET IdentityPacket TO BrowserIdentity['packet']" in page
assert 'SET IdentityPacket TO PowershellOutput' not in page
assert page.count('Javascript: VerifyBrowser Result=> GuardResult')==2
assert page.index('SET GuardProbeScript')<page.index('BROWSER_GUARD before workbook transfer')<page.index('SET LibraryPacketJson')
assert 'READY' not in probe and '%IdentityPacket%' not in probe
exe=os.getenv('SR_TEST_PWSH') or ('powershell.exe' if os.name=='nt' else 'pwsh')
banner="D\u00e9mo O'Brien (demo123)"
label="Sandbox Europe"
cases={
 'bare':('demo123',None),
 'banner':('demo123',dict(kind='VISIBLE_TENANT_ID',label=banner,confirmed=True)),
 'unconfirmed':('demo123',dict(kind='VISIBLE_TENANT_ID',label=banner,confirmed=False)),
 'label':('',dict(kind='VISIBLE_TEST_LABEL',label=label,testConfirmed=True)),
 'unknown':('demo123',dict(kind='UNEXPECTED'))}
scripts={}
for case,(tenant,target) in cases.items():
 frame={'settings':dict(tenantId=tenant,target=target),'workbook':'do-not-include','unrelated':'private'}
 data=base64.b64encode(json.dumps(frame).encode()).decode()
 run=ps.replace('%FrameB64%',data)
 out=subprocess.check_output([exe,'-NoProfile','-NonInteractive','-Command',run],timeout=30)
 for suffix in (b'',b'\r\n',b'\n',b' \r\n'):
  packet=json.loads(out+suffix)['packet']
  assert re.fullmatch('[a-zA-Z0-9+/]+=*',packet)
  assert json.loads(base64.b64decode(packet))==dict(id=tenant,target=target)
  scripts[case]=guard.replace('%IdentityPacket%',packet)
scripts['broken']=guard.replace('%IdentityPacket%','not-valid-base64!')
scripts['probe']=probe
# Render local synthetic documents only. The test supplies a location argument and never navigates.
code=(root/'tests/guard-dom.cjs').read_text(encoding='utf8')
payload=json.dumps(dict(scripts=scripts,banner=banner,label=label))
if '--chrome' not in sys.argv:
 subprocess.run(['node','tests/guard-dom.cjs'],cwd=root,input=payload,text=True,check=True)
else:
 with tempfile.TemporaryDirectory(prefix='guard-local-') as td:
  pagefile=Path(td)/'fixture.html'
  pagefile.write_text('<!doctype html><meta charset="utf-8"><body><main></main><script>const payload='+payload+';\n'+code+'\n</script></body>',encoding='utf8')
  chrome=os.environ['GUARD_CHROME']
  flags=['--headless','--disable-background-networking','--disable-extensions','--no-first-run','--no-default-browser-check','--disable-sync','--disable-component-update','--disable-gpu','--host-resolver-rules=MAP * ~NOTFOUND','--user-data-dir='+str(Path(td)/'profile'),'--dump-dom',pagefile.as_uri()]
  res=subprocess.run([chrome,*flags],capture_output=True,timeout=55,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
  html=res.stdout.decode('utf8','replace')
  result=re.search('<body[^>]*>(PASS [^<]+)</body>',html)
  if not result:raise AssertionError('Local Chromium check failed '+str(res.returncode)+' '+res.stderr.decode('utf8','replace')[-320:])
  print(result[1])
print('PASS 5 identity modes x 4 output endings. No additional frame fields in identity packet.')
