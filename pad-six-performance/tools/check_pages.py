"""Static Robin equivalence and local offline install tests. Does not invoke desktop PAD."""
import base64,io,json,os,re,subprocess,sys,tempfile,zipfile
from pathlib import Path
from hashlib import sha256
from build import BASE, ROOT, WORK, NAMES, STAMP, FOOTER, readbase, split_pages, crlf
from pad_text import literals, literal

PSLINE="Scripting.RunPowershellScript.RunScript Script: "+literal('%LocalScriptText%').replace('%%','%')+" ScriptOutput=> PowershellOutput"

def actions(s):
    # Pack complete PAD literals into one logical line. Never trim inside a literal.
    body,meta=s.split(FOOTER)
    assert not json.loads(meta)['ControlRepositorySymbols']
    spans=list(literals(body))
    for i,j,value in reversed(spans):
        body=body[:i]+body[i:j].replace('\n','\x01')+body[j:]
    lines=[x.strip().replace('\x01','\n') for x in body.split('\n') if x.strip()]
    stack=[]
    for action in lines:
        op=action.split()[0]
        if op in ('IF','LOOP'):stack.append(op)
        if op=='ELSE':assert stack.pop()=='IF';stack.append('ELSE')
        if op=='END':stack.pop()
        if action=='EXIT LOOP':assert 'LOOP' in stack
        if op=='CALL':assert action[5:] in NAMES[:-1]
        if op.startswith('Scripting.'):assert action==PSLINE
    assert not stack
    return lines

def boundary(code,i):
    d=0
    alt=None
    for j in range(i,len(code)):
        if code[j].startswith(('IF ','LOOP ')): d+=1
        if code[j]=='ELSE' and d==1: alt=j
        if code[j]=='END':
            d-=1
            if not d:return alt,j
    raise ValueError('Missing END')

def select(code,phase):
    if not code or not code[0].startswith('IF SixMode = '):return code
    alt,last=boundary(code,0)
    assert alt is not None and last==len(code)-1
    if code[0]=='IF SixMode = '+literal(phase)+' THEN':return code[1:alt]
    return select(code[alt+1:last],phase)

def page_check(actions_by_name):
    for n in NAMES[:-1]:
        assert select(actions_by_name[n],'CheckPages')==['SET PageReceipt TO '+literal(STAMP+'-'+n)],n
        seq=['SET PageReceipt TO '+literal(''),'CALL '+n,'IF PageReceipt <> '+literal(STAMP+'-'+n)+' THEN']
        i=actions_by_name['Main'].index(seq[1])
        assert actions_by_name['Main'][i-1:i+2]==seq
        assert actions_by_name['Main'][i+2].startswith('EXIT Code: 1 ') and actions_by_name['Main'][i+3]=='END'
    # Symbolically expand the complete call graph. The remaining program must be
    # identical to the approved monolith, including failure paths and script bodies.
    def expand(name,phase,stack=()):
        assert name not in stack
        lines=select(actions_by_name[name],phase)
        i=0
        while i<len(lines):
            line=lines[i]
            if line.startswith('SET SixMode TO '):
                phase=next(literals(line))[2]
            elif line.startswith('SET PageReceipt TO '):pass
            elif line.startswith('IF PageReceipt <> '):i+=2
            elif line.startswith('CALL '):
                yield from expand(line[5:],phase,stack+(name,))
            elif name=='Main' and line.startswith('SET ProgressText TO '):pass
            else:yield line
            i+=1
    return list(expand('Main',None))

def verify_pages(source):
    folder=ROOT/'pages'
    assert sorted(p.stem for p in folder.iterdir())==sorted(NAMES)
    expected=split_pages(source)
    result={}
    for name in NAMES:
        data=(folder/(name+'.txt')).read_bytes()
        assert data==crlf(expected[name]) and len(data)<60000
        assert data.isascii() and b'\0' not in data
        assert max(map(len,data.splitlines()))<=7300
        assert data.count(FOOTER.encode())==1
        for clipboard in (data,data.replace(b'\r\n',b'\n'),data.rstrip()):
            text=clipboard.decode().replace('\r\n','\n')
            lines=actions(text)
            assert lines==actions(expected[name])
        result[name]=lines
    raw=actions(source)
    original=[]
    # Check every byte against the pinned unbatched source.
    skip=False
    for a in raw:
        if a.startswith('SET BundleOffset TO '):
            i=int(a.split()[-1])//5400
            if i%3==0:original.append(a)
            continue
        if a.startswith('SET BundlePart TO ') and next(literals(a))[2]:
            original.append(a if i%3==0 else a.replace('TO $'+3*chr(39),'TO $'+3*chr(39)+'%BundlePart%'))
            skip=i%3!=2 and i!=25
            continue
        if skip:
            continue
        original.append(a)
    restored=page_check(result)
    assert restored==original,'Changed original action sequence'
    print('PASS: six page layouts, full expansion equals all',len(original),'release logical lines')
    for n in NAMES[:-1]:
        wrong=dict(result)
        wrong[n]=result[NAMES[(NAMES.index(n)+1)%5]]
        try:page_check(wrong)
        except AssertionError:pass
        else:raise ValueError('Did not catch wrong subflow')
    return restored

def parse_scripts(lines,tmp,ps):
    js=[]
    scripts=[]
    for action in lines:
        if not action.startswith('SET ') or ' TO $' not in action:continue
        value=next(literals(action))[2]
        if not value:continue
        if action.startswith('SET LocalScriptText TO '):
            scripts.append(value)
        if value.startswith('function ExecuteScript()'):
            js.append(value)
    # Parse every distinct PowerShell and JavaScript body outside PAD.
    for i,t in enumerate(dict.fromkeys(scripts)):
        (tmp/('action%d.ps1'%i)).write_bytes(crlf(t))
    for i,t in enumerate(dict.fromkeys(js)):
        p=tmp/('function%d.js'%i)
        p.write_text(re.sub(r'%[A-Za-z0-9]+%','1',t))
        subprocess.run(['node','--check',str(p)],check=True)
    cmd="""$ErrorActionPreference='Stop'
    Get-ChildItem -Recurse -Filter '*.ps1' | ForEach-Object {
      $e=$null
      [void][System.Management.Automation.Language.Parser]::ParseFile($_.FullName,[ref]$null,[ref]$e)
      if($e){throw ($_.Name+' '+$e[0].Message)}
    }"""
    subprocess.run([ps,'-NoProfile','-NonInteractive','-Command',cmd],cwd=tmp,check=True)
    print('PASS: PowerShell and JS parser checks, including the installed runtime')
    return scripts

def install(lines,tmp,ps):
    # Execute only the existing bootstrap in an isolated LOCALAPPDATA.
    # Each source literal is decoded using the project's Robin escape rules.
    scripts=[next(literals(a))[2] for a in lines if a.startswith('SET LocalScriptText TO ') and next(literals(a))[2]]
    stages=sum(a.startswith('SET BundleOffset TO ') for a in lines)
    inspect,stage,finish=scripts[0],scripts[1],scripts[1+stages]
    assert len(set(scripts[1:1+stages]))==1
    parts=[next(literals(a))[2] for a in lines if a.startswith('SET BundlePart TO ') and next(literals(a))[2]]
    offsets=[int(a.split()[-1]) for a in lines if a.startswith('SET BundleOffset TO ')]
    assert len(parts)==26 and stages in (9,26)
    batch=3 if stages==9 else 1
    parts=[''.join(parts[i:i+batch]).replace('%BundlePart%','') for i in range(0,26,batch)]
    payload=bytearray()
    for off,b in zip(offsets,parts):
        assert len(payload)==off
        payload.extend(base64.b64decode(b,validate=True))
    assert sha256(payload).hexdigest() in finish
    with zipfile.ZipFile(io.BytesIO(payload)) as z:
        files={n:z.read(n) for n in z.namelist()}
    assert len(files)==14 and all(sha256(b).hexdigest() in inspect for b in files.values())
    def invoke(text,**values):
        for k,v in values.items():text=text.replace('%'+k+'%',str(v))
        path=tmp/'check.ps1'
        path.write_bytes(crlf(text))
        stdout=subprocess.check_output([ps,'-NoProfile','-NonInteractive','-File',str(path)],
           env=dict(os.environ,LOCALAPPDATA=str(tmp)),cwd=tmp,text=True)
        return json.loads(stdout.strip())
    import time
    start=time.perf_counter()
    status=invoke(inspect)
    assert status['status']=='PREPARE',status
    token=status['token']
    def send(i):
        return invoke(stage,BundlePart=parts[i],BundleOffset=offsets[i],BundleToken=token)
    before=time.perf_counter()
    assert send(1)['status']=='ERROR'
    extra=time.perf_counter()-before
    for i in range(len(parts)):
        got=send(i)
        assert got['status']=='STAGED',got
        if i==0:
            before=time.perf_counter()
            assert send(i)['status']=='ERROR'
            extra+=time.perf_counter()-before
    finished=invoke(finish,BundleToken=token)
    assert finished['status']=='READY',finished
    warm=time.perf_counter()
    assert invoke(inspect)['status']=='READY'
    print('Cold setup %.2fs, warm inspect %.2fs'%(warm-start-extra,time.perf_counter()-warm))
    folder=tmp/'SR_Universal'/'Runtime'/'v1.4.6-api4.4'
    assert {p.name:p.read_bytes() for p in folder.iterdir()}==files
    assert not (tmp/'SR_Universal'/'InstallStage'/token).exists()
    p=folder/'DispatchRequest.js'
    p.write_bytes(b'corrupted fixture')
    assert invoke(inspect)['status']=='ERROR' and p.read_bytes()==b'corrupted fixture'
    p.write_bytes(files[p.name])
    print('PASS: cold setup, 26 chunks, 14 exact files, warm reuse, cleanup, out-of-order, duplicate and damaged file rejection')

if __name__=='__main__':
    if not __debug__:raise SystemExit('Run without -O')
    compare=sys.argv[1:]==['--before']
    flow=actions(readbase(BASE)) if compare else verify_pages(readbase(sys.argv[1] if len(sys.argv)>1 else BASE))
    ps=os.environ.get('PWSH','pwsh')
    with tempfile.TemporaryDirectory(prefix='pad six ') as d:
        install(flow,Path(d),ps)
        parse_scripts(flow,Path(d),ps)
