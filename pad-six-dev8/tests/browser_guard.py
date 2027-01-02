"""Exercise the published PAD literal after actual PowerShell stdout substitution."""
import json,sys,subprocess,os,base64
from pathlib import Path
from pad_text import literals
root=Path(__file__).resolve().parents[1]
page=Path(sys.argv[1]) if len(sys.argv)>1 else root/'pages/LibraryLookupEngine.txt'
s=page.read_text()
values=[v for _,_,v in literals(s)]
ps,=[v for v in values if '$identity=ConvertTo-Json' in v]
js,=[v for v in values if 'guard(tenantId,target)' in v]
wrapped=any(name+"['packet']" in s for name in ('BrowserIdentity','GuardEnvelope'))
if wrapped and "BrowserIdentity['packet']" in s:
 probe,=[v for v in values if 'function ExecuteScript()' in v and 'SR_GUARD_TEXT_OK' in v]
 assert subprocess.check_output(['node','-e',probe+';console.log(ExecuteScript())'],text=True).strip()=='SR_GUARD_TEXT_OK'
 assert "LOOP GuardAttempt FROM 1 TO 12" in s
 assert s.index('Javascript: GuardProbe') > s.index('WAIT 1',s.index('LOOP GuardAttempt'))
 assert 'Variables.ConvertJsonToCustomObject Json: PowershellOutput CustomObject=> BrowserIdentity' in s
 assert "SET IdentityPacket TO PowershellOutput" not in s
 assert s.count("IF GuardResult <> $'''READY''' THEN")==2
 assert s.count("Javascript: VerifyBrowser Result=> GuardResult")==2
tests=[]
for id,target,label in [('demo123',None,"Company Test 2 (demo123)"),('demo123',{'kind':'VISIBLE_TENANT_ID','label':'Acme (demo123)','confirmed':True},'Acme (demo123)'),('',{'kind':'VISIBLE_TEST_LABEL','label':'Café Test 2','testConfirmed':True},'Café Test 2')]:
 frame=base64.b64encode(json.dumps({'settings':{'tenantId':id,'target':target}},ensure_ascii=False).encode()).decode()
 output=subprocess.check_output([os.getenv('SR_TEST_PWSH','pwsh'),'-NoProfile','-NonInteractive','-Command',ps.replace('%FrameB64%',frame)]).decode('utf-8-sig')
 for ending in ('','\n','\r\n'):
  out=output.rstrip('\r\n')+ending
  packet=json.loads(out)['packet'] if wrapped else out
  tests.append([js.replace('%IdentityPacket%',packet),label,repr(ending)])
subprocess.run(['node',str(root/'tests/browser_guard.cjs')],input=json.dumps({'wrapped':wrapped,'tests':tests}),text=True,check=True)
