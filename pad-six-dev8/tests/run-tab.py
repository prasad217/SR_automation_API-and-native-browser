"""Headless Chrome rendering of a synthetic, local run tab. No real profile or network."""
import os, subprocess, tempfile, pathlib, re
root=pathlib.Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="sr-tab-") as folder:
    tmp=pathlib.Path(folder)
    cmd=r"""
$ErrorActionPreference='Stop'
. ./runtime/windows.ps1
$f=@{runDir=$env:SR_MOCK_DIR;runId='synthetic';settings=@{mode='Create';modules=@('screening_questions');internalApproved=$true;tenantId='demo'}}
Initialize-SRMonitor $f
Set-SRRunStatus $f.runDir 'READ_WORKBOOK' 'Reading example'
Set-SRRunStatus $f.runDir 'APPROVAL' 'Synthetic plan' ('http://127.0.0.1:54321/run/'+('a'*32)) ([datetime]::UtcNow.AddMinutes(15).ToString('o'))
"""
    subprocess.run([os.environ.get('SR_TEST_PWSH','powershell.exe'),'-NoProfile','-NonInteractive','-Command',cmd],env=dict(os.environ,SR_MOCK_DIR=folder),check=True,cwd=root)
    chrome=os.environ['GUARD_CHROME']
    flags=['--headless','--disable-background-networking','--disable-extensions','--no-first-run','--no-default-browser-check','--disable-sync','--disable-component-update','--disable-gpu','--host-resolver-rules=MAP * ~NOTFOUND','--user-data-dir='+str(tmp/'profile'),'--virtual-time-budget=3500','--dump-dom',(tmp/'run.html').as_uri()]
    res=subprocess.run([chrome,*flags],capture_output=True,timeout=55,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
    html=res.stdout.decode('utf8','replace')
    assert re.search('<title>.*Action needed.*Review changes.*</title>',html)
    assert 'id="act" href="http://127.0.0.1:54321/run/' in html
    assert 'Reading workbook</li>' in html and 'Review closes in ' in html
    print('PASS local Chrome status file, action title, active review link, countdown and history.')
