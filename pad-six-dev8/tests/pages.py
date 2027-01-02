"""Static PAD checks and byte-for-byte reconstruction, without native PAD."""
from pathlib import Path
import json,hashlib,re,base64,io,zipfile,subprocess
home=Path(__file__).resolve().parent
from pad_text import literals,mask
sha=lambda a:hashlib.sha256(a).hexdigest()
marker='# [ControlRepository][PowerAutomateDesktop]'
allowed=set('File.WriteText File.ReadTextFromFile.ReadText CALL ELSE END IF LOOP SET WAIT EXIT Display.ShowMessageDialog.ShowMessage Variables.ConvertJsonToCustomObject Scripting.RunPowershellScript.RunScript WebAutomation.ExecuteJavascript WebAutomation.GoToWebPage.GoToWebPage WebAutomation.LaunchChrome.AttachToChromeByUrl'.split())
def check(root):
 pages={p.stem:p for p in (root/'pages').glob('*.txt')}
 assert len(pages)==6
 pins=json.loads((root/'SHA256SUMS.json').read_text())
 for path,h in pins.items():assert sha((root/path).read_bytes())==h,path
 assert len(pins)==20
 commands,subs=set(),set()
 summary={};inline=[]
 for name,path in sorted(pages.items()):
  b=path.read_bytes()
  assert b==b.decode('ascii').replace('\r\n','\n').replace('\n','\r\n').encode('ascii') and b.endswith(b'\r\n')
  assert b'\n' not in b.replace(b'\r\n',b'') and b'\r' not in b.replace(b'\r\n',b'')
  s=b.decode('ascii').replace('\r\n','\n')
  assert s.count(marker)==1 and 'System.RunPower' not in s
  meta=json.loads(s.split(marker)[1])
  assert meta['ControlRepositorySymbols']==[] and not json.loads(meta['ImageRepositorySymbol']['Repository'])['Images']
  if name=='RuntimeSetup':assert s.splitlines()[7].strip()=='File.ReadTextFromFile.ReadText File: WorkerReply Encoding: File.TextFileEncoding.UTF8 Content=> PowershellOutput'
  if name=='RuntimeSetup':
   read='File.ReadTextFromFile.ReadText File: WorkerReply'
   assert s.count(read)==2 and s.count('ON ERROR REPEAT 5 TIMES WAIT 1')==2
   assert s.count('File.WriteText File: WorkerInput')==1
   assert 'TO 18000' not in s and 'WORKER_UNAVAILABLE' in s
   for line in s.split(read)[1:]:
    assert line.splitlines()[1:3]==['        ON ERROR REPEAT 5 TIMES WAIT 1','        END']
  original=expected=mask(s)
  if name=='RuntimeSetup':
   # These two handler clauses are part of the preceding action.
   expected=expected.replace('        ON ERROR REPEAT 5 TIMES WAIT 1\n        END\n','')

  for version in [s.rstrip('\n'),s.replace('\n','\r\n')]:
   assert mask(version).replace('\r\n','\n')==original
  stack=[]; count=0; ps=0
  for l in expected.splitlines():
   l=l.strip()
   if not l: continue
   a=l.split()[0];commands.add(a);assert a in allowed,l; count+=1
   if a in ['IF','LOOP']:stack.append(a)
   if a=='ELSE':assert stack.pop()=='IF';stack.append('ELSE')
   if a=='END':assert stack.pop()
   if l=='EXIT LOOP': assert 'LOOP' in stack
   if a=='CALL':
    target=l.split()[1];assert target in pages and name!=target;subs.add(target)
   if a.startswith('Scripting.'):
    ps+=1
    assert re.fullmatch(r'Scripting\.RunPowershellScript\.RunScript Script: LITERAL ScriptOutput=> \w+',l),l
  assert not stack
  blocks=list(literals(s))

  for first,last,v in blocks:
   if s[:first].endswith('SET LocalScriptText TO ') and v:
    inline.append(dict(page=name,script=re.sub('%[a-zA-Z0-9]+%','Sample',v)))
  summary[name]=dict(bytes=len(b),actions=count,ps=ps,longestLiteral=max(len(v) for _,_,v in blocks))
 assert summary["RuntimeSetup"]["ps"]==4 and "STAGED" in pages["RuntimeSetup"].read_text()
 main=pages['Main'].read_text()
 assert main.count('AttachToChromeByUrl')==1
 assert 'AttachToChromeByUrl TabUrl: PlannerURL' in main
 assert main.index("Boot['plannerUrl']") < main.index('AttachToChromeByUrl') < main.index('location.href===') < main.index("IF Boot['apiOnly'] = False THEN") < main.index('WebAutomation.GoToWebPage')
 # Every resident command has a fallback and an embedded, pinned handler.
 worker=(root/'runtime/LibraryLookupEngine_BootSyncJson.ps1').read_text(encoding='utf-8-sig')
 routes=re.findall(r"SET WorkerCommand TO \$'''([^']+)'''",'\n'.join(p.read_text() for p in pages.values()))
 assert len(routes)==7,len(routes)
 for msg in routes:
  name,*args,end=msg.split('|')
  assert end=='END' and all(re.fullmatch(r'%[A-Za-z]+%',a) for a in args)
  assert "'"+name+"'=@("+str(len(args))+",'"+pins['runtime/'+name+'.ps1']+"')" in worker
  assert len(args)==(root/'runtime'/(name+'.ps1')).read_text(encoding='utf-8-sig').splitlines()[0].count('[string]')-1
 assert set(pages)-subs=={'Main'}
 assert allowed==commands
 assert len(inline)==sum(r['ps'] for r in summary.values()),len(inline)
 (home/'inline.json').write_text(json.dumps(inline,indent=2)+'\n')
 raw=b''
 chunks=0
 pending=None
 for name in ('Main','WorkbookReader','LibraryLookupEngine','DispatchRequest','ReportEngine'):
  for line in pages[name].read_text().splitlines():
   line=line.strip()
   if line.startswith('SET BundleOffset TO '):
    assert pending is None and int(line.split()[-1])==len(raw)
    pending=''
   elif line.startswith('SET BundlePart TO '):
    value=line.split(chr(39)*3)[1]
    assert pending is not None and bool(pending)==value.startswith('%BundlePart%')
    data=value.removeprefix('%BundlePart%')
    assert 0<len(data)<=7200
    pending+=data
   elif line=='CALL RuntimeSetup' and lastline.startswith('SET BundlePart TO '):
    assert pending and len(pending)<=21600
    raw+=base64.b64decode(pending,validate=True)
    chunks+=1
    pending=None
   lastline=line
 assert pending is None and chunks==(len(raw)+16199)//16200
 setup='\n'.join(t for a,b,t in literals(pages['RuntimeSetup'].read_text()))
 assert sha(raw) in setup
 for name in subs:
  key='Six51-'+sha(raw)[:12]+'-'+name
  assert key in pages[name].read_text() and key in pages['Main'].read_text()
 z=zipfile.ZipFile(io.BytesIO(raw))
 assert len(z.namelist())==14 and z.testzip() is None
 assert sorted(z.namelist())==sorted(p.name for p in (root/'runtime').iterdir())
 for n in z.namelist():
  b=z.read(n)
  assert b==(root/'runtime'/n).read_bytes()
  assert setup.count("'"+n+"'='"+sha(b)+"'")==2
  if n.endswith('.ps1'):assert b.startswith(b'\xef\xbb\xbf')
  if n.endswith('.js'):subprocess.run(['node','--check',str(root/'runtime'/n)],check=True)
 key=sha(('\n'.join((root/'src'/n).read_text() for n in ['universal.js','runtime-bridge.js'])+'\n'.join((root/'src'/n).read_text() for n in ['browser-adapter.js','library-tail.js'])+(root/'src/read-batch.js').read_text()).encode())
 assert key in (root/'runtime/LibraryLookupEngine.js').read_text()
 assert key in (root/'runtime/LibraryLookupEngine_LibraryPacketJson.ps1').read_text()
 known=set(pins.values())|{sha(raw),key}
 for p in [*pages.values(),*(root/'runtime').glob('*.ps1')]:
  t=p.read_text(encoding='utf-8-sig')
  assert 'v1.4.5-api4.3' not in t
  for h in re.findall(r'(?<![a-f0-9])[a-f0-9]{64}(?![a-f0-9])',t):
   assert h in known,(p,h)
 return dict(pages=summary,inlineScripts=len(inline),chunks=chunks,bundleBytes=len(raw),bundleSha256=sha(raw),files=len(z.namelist()))
if __name__=='__main__':
 result=check(home.parent)
 (home.parent/'results/pages.json').write_text(json.dumps(result,indent=2)+'\n')
 print(result)