'use strict';
const assert=require('node:assert/strict'),fs=require('fs'),os=require('os'),vm=require('vm'),z=require('zlib'),path=require('path'),crypto=require('crypto');
const F=require(process.env.FIXTURE||'../../pad-universal/tests/synthetic-server.cjs');
const base=path.join(__dirname,'../scratch/SR_Universal/Runtime');
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
const read=file=>JSON.parse(fs.readFileSync(file,'utf8'));
const b64=x=>Buffer.from(JSON.stringify(x)).toString('base64');
async function test(mode){
 const app=fs.mkdtempSync(path.join(os.tmpdir(),'offline-six-')),run=path.join(app,'fixture');
 fs.mkdirSync(run);
 fs.cpSync(base,path.join(app,'SR_Universal/Runtime'),{recursive:true});
 const proc=require('child_process').spawn(process.env.PWSH||'pwsh',['-NoProfile','-NonInteractive','-File',path.join(__dirname,'bridge.ps1')],{env:{...process.env,LOCALAPPDATA:app},stdio:['pipe','pipe','inherit']});
 const iter=require('readline').createInterface({input:proc.stdout})[Symbol.asyncIterator]();
 const started=performance.now();
 let transfers=0,calls=0,scriptBytes=0,payloadBytes=0,rxChunks=0,txChunks=0,dispatchPolls=0,plannerPolls=0,psCalls=0,planMs=null;
 async function call(action,...args){
  psCalls++;
  proc.stdin.write(JSON.stringify({action,params:args.map(String)})+'\n');
  const line=await iter.next();
  assert(!line.done);
  const o=JSON.parse(line.value);
  if(['Upload','Append','TickAppend'].includes(action))transfers++;
  return o;
 }
 const checkpoint=()=>read(run+'/checkpoint.json');
 const save=async frame=>{fs.writeFileSync(run+'/fixture.json',JSON.stringify(frame));assert((await call('Fixture')).ok)};
 const journal=()=>fs.readFileSync(run+'/journal.jsonl','utf8').trim().split(/\r?\n/).map(JSON.parse);
 try{
  const srv=new F.SyntheticServer(run);
  for(let i=0;i<1000;i++)srv.state.questions.push(srv.question({name:'Q'+i,text:'Sample '+i,type:'info',scope:'library'}));
  const book=F.workbook([F.table('Screening Question Sets',['Set Name','Question Name','Job Ad Type','Org Field: Country','Required','Active'],Array.from({length:4},(_,i)=>['Set '+i,'Q1','Public','Fixtureland '+i,'No','No']))]);
  const frame={...F.frame(book,{...F.settings(),modules:['question_sets'],target:{kind:'VISIBLE_TENANT_ID',label:'Test (tenant-fixture)',confirmed:true}}),version:'1.3.3',runDir:run,runId:'synthetic',workerId:'fixture-worker'};
  await save(frame);
  let writes=0,approved=false,library=0,groups=0;
  class XHR {
   open(method,p){this.method=method;this.p=p}
   setRequestHeader(){} getResponseHeader(){return null}
   send(data){
    const {method,p}=this;
    if(method!=='GET'){
     writes++;assert(approved);assert.equal(method,'POST');
     assert.equal(checkpoint().trace.at(-1).request.tag,'write-set');
     assert.equal(journal().filter(x=>x.event==='WRITE_INTENT').length,writes);
    }
    const tag=method==='POST'?'create':'fixture';
    if(mode==='422')srv.faults.create='422';
    const r=srv.handle({path:p,method,tag,body:data===null?null:JSON.parse(data)});
    if(mode==='auth'&&srv.log.length===1)r.status=401;
    if(mode==='mismatch'&&method==='GET'&&p.startsWith('/settings/api/criteria-question-sets/'))r.body.name='Unexpected';
    if(mode==='duplicate'&&p==='/settings/api/screening-questions'&&approved)r.body.push({...r.body[1]});
    if(mode==='removed'&&p==='/settings/api/screening-questions'&&approved)r.body.splice(1,1);
    if(mode==='name'&&p==='/settings/api/criteria-question-sets'&&approved&&method==='GET')r.body.questionSets.push({id:'duplicate',name:'Set 0'});
    if(mode==='org'&&approved&&p.includes('country/values'))r.body.values.find(x=>x.id==='country-0').available=false;
    if(p==='/settings/api/screening-questions'&&++library>1&&mode==='changed')r.body[1].label='Changed';
    if(mode==='limit'&&srv.log.length===2)r.status=429;
    this.responseURL='https://www.smartrecruiters.com'+p;
    this.status=r.status;this.responseText=JSON.stringify(r.body);
    queueMicrotask(()=>{if(mode==='lost'&&method==='POST')this.onerror();else this.onload()});
   }
  }
  const banner={textContent:'Test (tenant-fixture)',isConnected:true,getClientRects:()=>[1]};
  const env={location:new URL('https://www.smartrecruiters.com/settings/screening-questions/library'),document:{querySelectorAll:s=>s==='*'?[banner]:[]},getComputedStyle:()=>({}),XMLHttpRequest:XHR,
   sessionStorage:{m:new Map(),getItem(k){return this.m.get(k)},setItem(k,v){this.m.set(k,v)}},
   performance,URL,crypto:crypto.webcrypto,TextDecoder,Uint8Array,unescape,encodeURIComponent,structuredClone,CompressionStream,DecompressionStream,Response,Blob,atob,btoa};
  if(mode==='fallback')delete env.structuredClone;
  env.window=env;
  const ctx=vm.createContext(env),execute=s=>(calls++,scriptBytes+=Buffer.byteLength(s),vm.runInContext(s+'\nExecuteScript()',ctx));
  async function take(packet,kind){
   const value=packet.inlineB64||env.__SRPadOutput.value;
   payloadBytes+=value.length;
   rxChunks+=packet.lastIndex+1;
   calls+=packet.lastIndex+1;
   assert.equal(value.length,packet.length);
   for(let i=0;i<=packet.lastIndex;i++){
    const sent=await call(kind==='tick'?'TickAppend':'Append',packet.id,kind,i,packet.length,value.slice(i*12000,(i+1)*12000));
    assert.notEqual(sent.status,'ERROR',sent.message);
   }
   return value
  }
  let cycles=0,control,reloaded=false;
  for(let cycle=1;cycle<=40;cycle++){
   cycles++;
   const a=await call('Packet',cycle);
   assert.equal(a.status,'READY',a.message);
   if(mode==='reload'&&cycle===3)vm.runInContext('window.__PADPlanner=undefined',ctx);
   if(mode==='reload'&&cycle===4)assert(a.recheck);
   txChunks+=a.lastIndex+1;
   for(let i=0;i<=a.lastIndex;i++){
    const u=await call('Upload',a.id,i,a.length,a.hash);
    assert.equal(execute(u.script),'OK')
   }
   assert.equal(execute(a.script),'STARTED');
   for(let i=0;i<300;i++){
    plannerPolls++;calls++;
    if(env.__srTransfer.result.status!=='WAIT')break;
    await sleep(6);
   }
   const info=env.__srTransfer.result;
   assert.equal(info.status,'READY',info.message);
   const value=info.inlineB64||env.__SRPadOutput.value;
   const raw=info.codec==='gzip'?z.gunzipSync(Buffer.from(value,'base64')).toString():value;
   const tick=JSON.parse(Buffer.from(raw,'base64'));
   if(tick.kind==='APPROVAL'){
    assert.equal(tick.frame.plan.ops.length,4);
    assert(tick.frame.plan.ops.every(x=>x.status==='READY'),JSON.stringify(tick.frame.plan.ops.map(x=>x.code)));
    planMs=Math.round(performance.now()-started);
    approved=true;const f=tick.frame;
    f.phase='EXECUTE';f.approvedFingerprint=f.plan.fingerprint;f.trace=[];
    await save(f);
    continue;
   }
   if(tick.kind==='NEED_CONTEXT')reloaded=true;
   await take(info,'tick');
   control=await call('Report',info.id,'tick',info.length,info.lastIndex,info.inlineB64,cycle,info.codec,a.id);
   assert.notEqual(control.status,'ERROR',control.message+' at '+cycle+' '+tick.kind);
   if(control.status==='CONTINUE')continue;
   if(control.status!=='REQUEST')break;
   groups++;
   const packet=control.dispatch;assert.equal(packet.status,'READY');
   const poll=vm.runInContext(packet.script+';ExecuteScript',ctx);
   let meta;
   for(let i=0;i<160;i++){
    dispatchPolls++;calls++;scriptBytes+=Buffer.byteLength(packet.script);
    meta=JSON.parse(poll());
    if(!meta.pending)break;
    await sleep(4)
   }
   assert(!meta.pending);
   const before=srv.log.length;
   assert.deepEqual(JSON.parse(poll()),meta);assert.equal(srv.log.length,before);
   const wire=await take(meta,'response');
   const submit=(nonce=packet.nonce)=>call('Receipt',meta.id,'response',meta.length,meta.lastIndex,meta.inlineB64,nonce,'True');
   if(cycle===1&&mode!=='auth'){
    assert(wire.startsWith('GZ01'));
    assert.equal((await submit('f'.repeat(32))).status,'ERROR');
    const file=run+'/transport-response-'+meta.id+'.b64';
    assert(fs.existsSync(file));
    fs.writeFileSync(file,wire.slice(0,36)+'0'.repeat(64)+wire.slice(100));
    assert.equal((await submit()).status,'ERROR');
    fs.writeFileSync(file,wire);
   }
   const ack=await submit();
   assert.equal(ack.status,'CONTINUE',ack.message+' at receipt '+cycle);
   if(cycle===1)assert.equal((await submit()).status,'ERROR');
  }
  const events=journal(),receipts=events.filter(e=>e.event==='REQUEST_RECEIPT');
  assert.equal(receipts.length,srv.log.length);
  assert(receipts.every(e=>e.browserMs>=0&&e.groupSize<=4));
  if(mode==='auth'){assert.equal(writes,0);assert.equal(srv.log.length,1);assert.equal(control.status,'HALTED')}
  else if(mode==='limit'){assert.equal(writes,0);assert.equal(srv.log.length,2);assert.equal(control.status,'HALTED')}
  else if(['mismatch','lost'].includes(mode)){assert.equal(writes,1);assert.equal(control.status,'HALTED');assert.equal(events.filter(x=>x.event==='OUTCOME').at(-1).outcome.status,'WRITE_UNCONFIRMED')}
  else if(['changed','duplicate','removed'].includes(mode)){assert.equal(writes,0);assert.equal(events.filter(x=>x.outcome?.code==='STALE_QUESTION_DEPENDENCY').length,4)}
  else if(['name','org'].includes(mode)){
    assert.equal(writes,3);assert.equal(control.status,'COMPLETE');assert.equal(srv.state.sets.some(x=>x.name==='Set 0'),false);
    assert.equal(events.filter(x=>x.outcome?.code===(mode==='name'?'DUPLICATE_CONFLICT':'STALE_ORG_VALUE')).length,1);
  }
  else if(mode==='422'){
    assert.equal(writes,4);assert.equal(srv.state.sets.length,4);
    assert.equal(events.filter(x=>x.outcome?.status==='CREATED_INACTIVE').length,4);
  }
  else{
    assert.equal(control.status,'COMPLETE');assert.equal(writes,4);
    const stats=events.filter(x=>x.event==='FRAME_STATS');
    assert.equal(stats.length,cycles);
    assert(stats.filter(x=>x.cached).every(x=>x.scriptChars<1000));
    assert.equal(stats[0].cached,false);
    assert.equal(srv.log.length,28);assert.equal(groups,mode==='fallback'?28:13);
    assert.equal(read(run+'/report.json').summary.fullyVerified,4);
    assert(srv.state.sets.every(s=>!s.active&&s.questions[0].name==='Q1'));
    assert.equal(reloaded,mode==='reload');
  }
  console.log(mode,{planMs,elapsedMs:Math.round(performance.now()-started),browserSteps:calls,scriptBytes,payloadBytes,rxChunks,txChunks,dispatchPolls,plannerPolls,bridgeCalls:psCalls,cycles,groups,requests:receipts.length,writes,transfers,modeledPs:4+cycles*2+groups+transfers,cached:events.filter(e=>e.cached).length});
 }finally{proc.stdin.end();fs.rmSync(app,{recursive:true,force:true})}
}
(async()=>{for(const m of process.argv.length>2?process.argv.slice(2):['success','changed','limit','lost','reload','auth','mismatch','duplicate','removed','name','org','422','fallback'])await test(m)})().catch(e=>{console.error(e);process.exitCode=1})
