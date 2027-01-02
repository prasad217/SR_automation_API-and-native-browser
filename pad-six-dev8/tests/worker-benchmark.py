"""Offline packet microbenchmark, no Chrome, credentials or external calls."""
from pathlib import Path
import time,os,tempfile,json,subprocess,shutil,uuid
root=Path(__file__).resolve().parents[1]
exe=os.getenv('SR_TEST_PWSH') or ('powershell.exe' if os.name=='nt' else 'pwsh')
with tempfile.TemporaryDirectory() as temp:
 home=Path(temp)
 runtime=home/'SR_Universal'/'Runtime'/'v1.5.1-dev8.1'
 shutil.copytree(root/'runtime',runtime)
 env=dict(os.environ,LOCALAPPDATA=temp,POWERSHELL_TELEMETRY_OPTOUT='1')
 run=home/'run';run.mkdir()
 head={'version':'1.5.1-dev8.1','runId':'synthetic','runDir':str(run),'phase':'DISCOVER','cursor':0,'trace':[],'settings':{'mode':'Analyze'}}
 (run/'checkpoint.json').write_text(json.dumps(head),encoding='utf-8')
 token=uuid.uuid4().hex
 box=run/('worker-'+token);box.mkdir()
 (run/'current-worker').write_text(token)
 def cmd(name,*args):
  return [exe,'-NoProfile','-NonInteractive','-File',str(runtime/(name+'.ps1')),str(run),*args]
 op='LibraryLookupEngine_LibraryPacketJson'
 def check(result):
  obj=json.loads(result)
  assert obj['status']=='READY' and 'startTransfer(' in obj['script']
 n=8
 start=time.monotonic()
 for j in range(n):check(subprocess.check_output(cmd(op,str(2+j)),timeout=20,env=env))
 standalone=time.monotonic()-start
 start=time.monotonic()
 worker=subprocess.Popen(cmd('LibraryLookupEngine_BootSyncJson','-Resident',token),env=env)
 try:
  while not (box/'ready').exists():
   assert worker.poll() is None and time.monotonic()-start<12
   time.sleep(.1)
  for j in range(n):
   reply=box/'reply'
   reply.write_text('WAIT',encoding='utf-8-sig')
   (box/'inbox').write_text(op+'|'+str(2+j)+'|END',encoding='utf-8-sig')
   result='WAIT'
   for i in range(200):
    time.sleep(.1)
    try:
     result=reply.read_text(encoding='utf-8-sig')
    except PermissionError:
     # A Windows file replacement may be in progress. Never resend the command.
     continue
    if result!='WAIT':break
   check(result)
  elapsed=time.monotonic()-start
  print(f'{n} warm packet builds. Separate processes {standalone:.2f}s. One worker {elapsed:.2f}s including startup and 100ms polling.')
 finally:
  (box/'stop').touch()
  worker.wait(timeout=8)
