// Local synthetic replay. No PAD process, tenant, API, browser profile or workbook required.
const fs=require('node:fs'),os=require('node:os'),path=require('node:path'),vm=require('node:vm');
const {spawn}=require('node:child_process'),crypto=require('node:crypto'),assert=require('node:assert/strict');
const root=path.resolve(process.argv[2]||path.join(__dirname,'..'));
const page=fs.readFileSync(path.join(root,'pages/LibraryLookupEngine.txt'),'ascii');
const step=Number(page.match(/LOOP UploadIndex FROM 0 TO UploadLastIndex STEP (\d+)/)[1]);
const grouped=page.includes('IF ReceiveBatch.Length >= 96000 THEN');
assert.ok((step===8&&grouped)||(step===1&&!grouped));
const version=fs.readFileSync(path.join(root,'runtime/LibraryLookupEngine_BootSyncJson.ps1'),'utf8').match(/Runtime\\v([\d.a-z-]+)/)[1];
const dir=fs.mkdtempSync(path.join(os.tmpdir(),'sr-wire-')),file=(...p)=>path.join(dir,...p);
const dest=file('SR_Universal','Runtime','v'+version);
fs.cpSync(path.join(root,'runtime'),dest,{recursive:true});
const uuid=()=>crypto.randomUUID().replaceAll('-',''),session=uuid(),box=n=>file('worker-'+session,n);
fs.mkdirSync(box(''));fs.writeFileSync(file('current-worker'),session);
const child=spawn(process.env.SR_TEST_PWSH||'powershell.exe',['-NoProfile','-NonInteractive','-File',path.join(dest,'LibraryLookupEngine_BootSyncJson.ps1'),'-padRunFolder',dir,'-Resident',session],{env:{...process.env,LOCALAPPDATA:dir},windowsHide:true});
const exit=new Promise(resolve=>child.on('exit',resolve));
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
let stderr='';child.stderr.on('data',b=>stderr+=b);child.stdout.on('data',b=>stderr+=b);
const read=f=>fs.readFileSync(f,'utf8').replace(/^\uFEFF/,'');
async function wait(f){
 for(let n=0;n<400;n++){
  await sleep(50);
  let s;try{s=read(f)}catch(e){if(!['EBUSY','EPERM','ENOENT','EACCES'].includes(e.code))throw e}
  if(s&&s!=='WAIT')return s;
  assert.equal(child.exitCode,null,stderr);
 }
 throw Error('Worker timeout');
}
let calls=0;
async function exchange(msg){
 fs.writeFileSync(box('reply'),'\uFEFFWAIT');
 fs.writeFileSync(box('inbox'),'\uFEFF'+msg+'|END');
 const answer=JSON.parse(await wait(box('reply')));
 assert.equal(answer.status,'READY',answer.message);
 calls++;return answer;
}
function data(chars){return crypto.randomBytes(chars*3/4).toString('base64')}
(async()=>{
 try{
  await wait(box('ready'));
  const start=performance.now();
  for(const [inputChars,outputChars] of [[3176608,161500],[71024,237264],[115864,228828]]){
   const input=data(inputChars),output=data(outputChars),id=uuid(),cx=vm.createContext({});cx.window=cx;
   const hash=crypto.createHash('sha256').update(input).digest('hex').toUpperCase();
   fs.writeFileSync(file('transport-frame-'+id+'.b64'),input);
   const before=calls;
   for(let i=0;i<Math.ceil(input.length/65536);i+=step){
    const r=await exchange(['LibraryLookupEngine_UploadJson',id,i,input.length,hash].join('|'));
    if(grouped)assert.equal(r.last,r.scripts.length-1);
    for(const script of grouped?r.scripts:[r.script])assert.equal(vm.runInContext(script+';ExecuteScript()',cx),'OK');
   }
   assert.equal(cx.__SRPadFrame.parts.join('')===input,true);
   const uploaded=calls-before;
   cx.__SRPadOutput={value:output,id};
   const code=page.match(/SET ReceiveScript TO \$'''(function ExecuteScript.*)'''/)[1].replaceAll("\\'","'").replaceAll('%ReceiveId%',id).replaceAll('%ReceiveLength%',output.length);
   let batch='';
   const total=Math.ceil(output.length/12000);
   for(let i=0;i<total;i++){
    const s=vm.runInContext(code.replaceAll('%ReceiveIndex%',i)+';ExecuteScript()',cx);
    batch+=(grouped?'.':'')+s;
    if(!grouped||batch.length>=96000||i===total-1){
     await exchange(['ReportEngine_AppendJson',id,'tick',i,output.length,batch].join('|'));
     batch='';
    }
   }
   assert.equal(read(file('transport-tick-'+id+'.b64'))===output,true);
   console.log({uploadChunks:cx.__SRPadFrame.parts.length,returnChunks:total,uploadCalls:uploaded,returnCalls:calls-before-uploaded});
  }
  const journal=read(file('journal.jsonl')).trim().split(/\r?\n/).map(x=>JSON.parse(x));
  assert.equal(journal.length,calls);assert.equal(calls,grouped?17:107);
  console.log(JSON.stringify({version,calls,pollMs:50,elapsedMs:Math.round(performance.now()-start),workerMs:journal.reduce((a,b)=>a+b.elapsedMs,0),byteEquality:true}));
 }finally{
  fs.writeFileSync(box('stop'),'1');
  if(await Promise.race([exit,sleep(2000).then(()=>true)])===true)child.kill();
  await exit;fs.rmSync(dir,{recursive:true,force:true,maxRetries:4});
 }
})().catch(e=>{console.error(e);process.exitCode=1});
