"""Exercise the installed selector over loopback. Replace only the Chrome launcher."""
import base64, http.client, json, os, re, subprocess, tempfile, time
from pathlib import Path
from unpack import dest, root, extract

def session(cancel):
    with tempfile.TemporaryDirectory() as tmp:
        # No URL or session token is written to disk.
        cmd = """
$ErrorActionPreference='Stop'
function Start-Process($FilePath,$ArgumentList){
 if($FilePath -ne 'chrome.exe'){throw 'Unexpected launch'}
 [Console]::WriteLine($ArgumentList[1])
}
& (Join-Path $env:QA_RUNTIME 'WorkbookReader_BootJson.ps1')
"""
        import shutil
        rt=Path(tmp)/dest.relative_to(root/'scratch')
        shutil.copytree(dest,rt)
        start=time.perf_counter()
        proc=subprocess.Popen([os.getenv('PWSH','powershell.exe'),'-NoProfile','-NonInteractive','-Command',cmd],
            env=dict(os.environ,LOCALAPPDATA=tmp,QA_RUNTIME=str(rt)),stdout=subprocess.PIPE,text=True)
        try:
            url=proc.stdout.readline().strip()
            match=re.fullmatch(r'http://127\.0\.0\.1:(\d+)(/run/[a-f0-9]{32})',url)
            assert match,'No selector URL'
            def request(data=None,expected=200):
                conn=http.client.HTTPConnection('127.0.0.1',int(match[1]),timeout=25)
                try:
                    conn.request('GET' if data is None else 'POST',match[2],None if data is None else json.dumps(data),
                         {'Origin':url.split('/run/')[0],'Content-Type':'application/json'})
                    res=conn.getresponse()
                    body=res.read().decode()
                    assert res.status==expected,(res.status,expected)
                    return body
                finally:conn.close()
            html=request()
            print('Process start to selector HTML %.3fs'%(time.perf_counter()-start))
            token=re.search(r"csrf='([a-f0-9]{64})'",html)[1]
            request(dict(action='cancel',csrf='wrong'),403)
            if cancel:
                request(dict(action='cancel',csrf=token))
            else:
                data=dict(action='start',csrf=token,modules=['screening_questions'],mode='Analyze',
                    browserConfirm=True,tenant='tenant-fixture',fileName='sample.xlsx',workbook='AAAA')
                request(data,400)
                data['workbook']=base64.b64encode((root/'samples/API44_Sample_Workbook.xlsx').read_bytes()).decode()
                start=time.perf_counter()
                assert json.loads(request(data))['ok']
                print('Upload to accepted %.3fs'%(time.perf_counter()-start))
            result=json.loads(proc.communicate(timeout=20)[0])
            assert result['status']==('CANCELLED' if cancel else 'READY')
            if not cancel:
                run=Path(result['runDir'])
                assert run.resolve().is_relative_to(Path(tmp).resolve())
                disk=json.loads((run/'checkpoint.json').read_text(encoding='utf-8-sig'))
                ctx=Path(disk['contextFile'])
                assert ctx.resolve().parent==run.resolve()
                sheets=json.loads(ctx.read_text(encoding='utf-8-sig'))['workbook']['sheets']
                assert [(x['name'],len(x['rows'])) for x in sheets]==[('Screening Questions',3)]
                assert disk['phase']=='DISCOVER' and disk['settings']['modules']==data['modules']
        finally:
            if proc.poll() is None:proc.kill()
            proc.wait()

if __name__=='__main__':
    extract()
    session(True)
    session(False)
