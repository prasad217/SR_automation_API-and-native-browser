'use strict';
// Simulate PAD and PowerShell transitions. Use both released JavaScript transfer adapters.
// Replace only boundary checks against the live DOM and network IO, no tenant traffic.
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm'),z=require('node:zlib'),assert=require('node:assert/strict'),{createHash}=require('node:crypto');
const F=require('./synthetic-server.cjs'),{config,fake,book}=require('./six-fixture.cjs');
const b64=s=>Buffer.from(s).toString('base64'), un=s=>Buffer.from(s,'base64'), pack=o=>b64(JSON.stringify(o)),unpack=s=>JSON.parse(un(s)),digest=b=>createHash('sha256').update(b).digest('hex');
const counts=xs=>Object.fromEntries([...new Set(xs)].map(x=>[x,xs.filter(y=>x===y).length]));
function make(which,dispatch){
 const root=path.join(__dirname,'../runtime');
 const text=k=>fs.readFileSync(path.join(root,k),'utf8').replaceAll('\r','');
 const metas=Array.from((text('LibraryLookupEngine_LibraryPacketJson.ps1')+'\n'+text('DispatchRequest_DispatchPacketJson.ps1')).matchAll(/\$meta=@'\n([\s\S]+?)\n'@/g),m=>m[1]);
 assert.equal(metas.length,2);
 const cx=vm.createContext({Blob,TextDecoder,TextEncoder,Response,CompressionStream,DecompressionStream,atob,btoa,crypto,dispatchMock:dispatch,setTimeout});cx.window=cx;
 const mock='window.SRBrowser.guard=()=>{};window.SRBrowser.dispatch=dispatchMock;\n';
 const inner=text('LibraryLookupEngine.js').replace('function ExecuteScript() {','function __SRPadTick(inputFrame) {').replace("const frame=decode('__SR_FRAME_PACKET__');",mock+'const frame=inputFrame;');
 const start=new vm.Script('(function(){\n'+inner+'\n'+metas[0]+'\nreturn startTransfer(id,parts,length,inline);})()');
 const req=text('DispatchRequest.js').replace('function ExecuteScript() {','function __SRPadDispatch() {').replace("const f=decode('__SR_FRAME_PACKET__');",mock+"const f=decode(mini);").replace("decode('__SR_REQUEST_PACKET__')","decode(pkt)");
 const ext=new vm.Script('(function(){\n'+req+'\n'+metas[1]+'\n'+'return receive(id,nonce);'+'})()');
 const warm=new vm.Script("(function(){\n"+metas[0]+"\nreturn startTransfer(id,parts,length,inline);})()");
 const metrics={cold:0,groups:0,inputChars:0,outputChars:0,uploadChunks:0,downloadChunks:0,engineCycles:0,dispatchCalls:0,batchedReads:0,compressedReceipts:0};
 const packet=m=>{
  assert.equal(m.id,cx.id);let s=m.inlineB64||cx.__SRPadOutput.value;assert.equal(s.length,m.length);
  metrics.outputChars+=s.length;metrics.downloadChunks+=m.lastIndex+1;
  if(m.codec==='gzip')s=z.gunzipSync(un(s)).toString('ascii');
  if(s.startsWith('GZ01')){
   assert.equal(s.slice(4,36),cx.nonce);
   const bytes=z.gunzipSync(un(s.slice(100)));assert.equal(digest(bytes),s.slice(36,100));metrics.compressedReceipts++;
   return JSON.parse(bytes);
  }
  return unpack(s);
 };
 let n=0;
 const next=()=>String(++n).padStart(32,'0');
 return {metrics,invalidate(){vm.runInContext("window.__sr51=undefined; window.SRUniversal=undefined; window.SRBridge=undefined; window.SRBrowser=undefined; window.__SRBuild=undefined",cx)},async engine(frame,ctx){
  const input=b64(z.gzipSync(JSON.stringify(ctx?[frame,ctx]:[frame])));cx.id=next();cx.length=input.length;
  metrics.engineCycles++;metrics.inputChars+=input.length;
  cx.parts=0;cx.inline=input;
  if(input.length>65536){const parts=input.match(/.{1,65536}/g);cx.parts=parts.length;cx.inline='';cx.__SRPadFrame={id:cx.id,parts,length:cx.length};metrics.uploadChunks+=cx.parts}
  if(ctx)metrics.cold++; (ctx?start:warm).runInContext(cx,{timeout:4000});
  for(let i=0;cx.__srTransfer.result.status==='WAIT'&&i<8000;i++)await new Promise(r=>setTimeout(r,1));
  assert.equal(cx.__srTransfer.result.status,'READY',cx.__srTransfer.result.message);
  const step=packet(cx.__srTransfer.result);metrics.batchedReads+=step.readTimings?.length||0;
  if(step.readTimings?.length)metrics.groups++;
  if(['OUTCOME','REQUEST'].includes(step.kind))assert.deepEqual(step.writeReceipts||[],frame.trace.filter(t=>t.request.write).map(t=>t.nonce));
  if(step.frame.receipts){assert.deepEqual(step.frame.receipts,frame.trace.map(t=>t.nonce));step.frame.trace=frame.trace;delete step.frame.receipts}
  return step;
 }, async send(frame,q){
  metrics.dispatchCalls++;cx.id=next();cx.nonce=next();cx.pkt=pack(q);cx.mini=pack({runId:frame.runId,objectKey:frame.objectKey,trace:[{nonce:cx.nonce}]});
  for(let i=0;i<500;i++){
   const m=JSON.parse(ext.runInContext(cx,{timeout:3000}));
   if(!m.pending)return {nonce:cx.nonce,request:q,response:packet(m)};
   await new Promise(r=>setTimeout(r,2));
  }throw Error('dispatch expired');
 }}
}
async function compare(which,scenario){
 const only=scenario==='fourSets',s=fake(only?998:1000);
 const skipped=scenario.startsWith('missing'),log=[],outcomes=[],plan=[];let prompts=0,choiceCount=0,verifyError;
 const dispatch=q=>{
  log.push(q);
  if(q.tag==='question-inventory'&&scenario==='rateLimit')return {status:429,body:{message:'Rate limited'},retryAfter:'5'};
  if(q.tag==='fresh-set-constraints'&&scenario==='appeared'&&!s.state.sets.length)s.state.sets.push({id:s.id(),active:false,defaultSet:false,name:'Set 0',jobAdType:'PUBLIC',questions:[]});
  if(q.tag==='write-set'&&scenario==='http409')return {status:409,body:{message:'Rejected'}};
  if(q.tag==='write-set'&&scenario==='lost'){s.handle(q);return {status:0,body:{}}}
  if(q.tag==='pre-set-question-dependencies'&&scenario==='drift')s.state.questions[2].deleted=true;
  return s.handle(q);
 };
 try{
  if(only)for(const l of ['A','B'])s.state.questions.push(s.question({name:'New '+l,text:'New '+l+'?',type:'info',scope:'library'}));
  const harness=make(which,dispatch);
  const settings=config();settings.localPreflight=true;if(only)settings.modules=['question_sets'];
  if(scenario==='analyze')settings.mode='Analyze';
  const updating=['update','updateRecheck','updateSets','updateMissing'].includes(scenario);
  if(updating)settings.mode='Update';
  let originals;
  if(['update','updateRecheck','updateSets'].includes(scenario)){
   s.request=async q=>s.handle(q);
   const seed=await F.drive(require('../src/universal.js'),F.frame(book(),config()),s);
   assert.equal(seed.outcomes.length,6);
   originals=s.state.sets.map(x=>x.id).concat(s.state.questions.slice(-2).map(x=>x.id));
  }
  const input=book({invalid:skipped,withoutQuestions:only,active:scenario==='activate'||scenario==='missingActive'});
  if(['update','updateRecheck','updateSets'].includes(scenario)){
   if(['update','updateRecheck'].includes(scenario))for(const row of input.sheets[0].rows.slice(1))row.cells.B={value:'Updated wording',raw:'Updated wording'};
   for(const sheet of input.sheets.slice(1))sheet.rows[3].cells.E={value:'No',raw:'No'};
  }
  if(["unresolved","holdSet"].includes(scenario))input.sheets[1].rows[3].cells.B={value:"Unknown",raw:"Unknown"};
  let saved,ctx=F.frame(input,settings);
  ctx.version='1.5.1-dev6';ctx.runId='20261230_120000_aaaaaaaa';ctx.runDir='fixture';
  const compact=o=>{const {plan,model,inventory,workbook,choices,resolution,...rest}=o;return {...rest,bridge:true,objectKey:plan?.ops?.[o.cursor]?.key||o.objectKey||'discovery'}};
  let f=compact(ctx); f.contextHash='a'.repeat(64);f.contextFile='fixture.json';
  for(let t=0;t<200;t++){
   if(scenario==="reload"&&t===2)harness.invalidate();
   const step=await harness.engine(f,ctx);ctx=null;f=step.frame;
   if(step.kind==="NEED_CONTEXT"){assert.equal(scenario,"reload"); ctx={...saved,...f};delete ctx.bridge;continue}
   if(step.kind==="REQUEST"){f.trace.push(await harness.send(f,step.request));continue}
   if(step.kind==='APPROVAL'){
    if(f.phase==='RESOLVE'){
     prompts++;choiceCount+=f.resolution.tasks.length;
     f.choices=f.resolution.tasks.map(t=>scenario==='unresolved'?'omit':'skip');
     ctx=f;f=compact(ctx);continue;
    }
    plan.push(...f.plan.ops.map(o=>[o.status,o.code]));
    assert.equal(log.filter(q=>q.write).length,['rerun','updateRecheck'].includes(scenario)&&harness.metrics.firstRunWrites||0);
    if(scenario==='decline'||settings.mode==='Analyze'||!f.plan.ops.some(o=>o.status==='READY'))break;
    saved=structuredClone(f);f.phase='EXECUTE';f.approvedFingerprint=f.plan.fingerprint;f.cursor=0;f.trace=[];f=compact(f);continue;
   }
   if(step.kind==='OUTCOME'){outcomes.push(step.outcome);if(step.outcome.halt||step.outcome.status==='WRITE_UNCONFIRMED')break;f.cursor++;f.trace=[];f.reconcile=false;continue}
   if(step.kind==='COMPLETE'){
    if(['rerun','updateRecheck'].includes(scenario) && !harness.metrics.firstRunWrites){
     harness.metrics.firstRunWrites=log.filter(q=>q.write).length;
     ctx=F.frame(structuredClone(input),settings);ctx.version='1.5.1-dev6';ctx.runId='20261230_120000_bbbbbbbb';ctx.runDir='fixture2';
     f=compact(ctx);f.contextHash='b'.repeat(64);f.contextFile='fixture2.json';continue;
    }
    break;
   }
   if(step.kind==='ERROR' && scenario==='rateLimit'){outcomes.push(step.error);break}
   throw Error(JSON.stringify(step.error||step.kind))
  }
  if(['update','updateRecheck','updateSets'].includes(scenario)){
   assert.deepEqual(s.state.sets.map(x=>x.id).concat(s.state.questions.slice(-2).map(x=>x.id)),originals);
   assert.equal(s.state.questions.length,1002);
   assert.equal(s.state.sets.length,4);

   assert.ok(s.state.sets.every(x=>x.questions[2].required===(scenario==='update')));
   assert.ok(log.filter(q=>q.write).every(q=>q.method==='PUT'||(q.method==='UI'&&q.body.existingId)));
  }
  const actual=s.state.sets.map(x=>x.questions.length);
  const assignmentsMatch=s.state.sets.every(set=>{
    const i=Number(set.name.split(' ').pop());
    return set.questions.length===20&&set.questions.every((q,j)=>q.name===(j===0?'New A':j===1?'New B':'Fixture '+(i*20+j))&&q.required===(['updateSets','updateRecheck'].includes(scenario)&&j===2?false:true)&&q.id===s.state.questions.find(x=>x.name===q.name).id)
  });
  return {which,scenario,requests:log.length,writes:log.filter(q=>q.write).length,...harness.metrics,prompts,choiceCount,plan:counts(plan.map(p=>p[1]||p[0])),result:counts(outcomes.map(o=>o.code||o.status)),sets:actual,assignmentsMatch:actual.length?assignmentsMatch:null,active:s.state.sets.filter(x=>x.active).length,requestTypes:counts(log.map(q=>q.tag))};
 }finally{s.clean()}
}
(async()=>{
 const results=[];
 for(const scenario of ['update','updateRecheck','updateSets','decline','updateMissing','normal','fourSets','missingUI','unresolved','holdSet','reload','analyze','lost','http409','drift','activate','missingActive','rateLimit','rerun','appeared']){
  {const which='api51';
   const r=await compare(which,scenario);results.push(r);const {requestTypes,...out}=r;console.log(JSON.stringify(out));
  }
 }
 const cases=Object.fromEntries(results.map(r=>[r.scenario,r]));
 const {normal,fourSets,missingUI,missingActive,unresolved,analyze,lost,http409,drift,activate,rateLimit,rerun,appeared,reload}=cases;
 for(const r of [normal,fourSets,activate,reload,rerun]){
  assert.deepEqual(r.sets,[20,20,20,20]);assert.equal(r.assignmentsMatch,true);assert.equal(r.prompts,0);
 }
 assert.equal(cases.update.result.UPDATED_VERIFIED,2);
 assert.equal(cases.update.plan.ASSIGNMENT_ID_MISMATCH,4);
 const repeat=cases.updateRecheck;
 assert.equal(repeat.firstRunWrites,2);
 assert.equal(repeat.writes,6);
 assert.equal(repeat.result.UPDATED_VERIFIED,6);
 assert.equal(repeat.result.EXISTING_VERIFIED,2);
 assert.equal(repeat.assignmentsMatch,true);
 assert.equal(repeat.active,0);
 assert.equal(cases.updateSets.result.UPDATED_VERIFIED,4);
 assert.equal(cases.updateSets.writes,4);
 assert.equal(cases.updateSets.assignmentsMatch,true);
 assert.equal(cases.update.assignmentsMatch,true);
 assert.equal(cases.update.writes,2);
 assert.equal(cases.updateMissing.writes,0);
 assert.equal(cases.updateMissing.plan.UPDATE_TARGET_MISSING,6);
 assert.equal(cases.decline.plan.READY,6);assert.equal(cases.decline.writes,0);
 assert.equal(normal.result.CREATED_VERIFIED,6);assert.equal(normal.cold,1);
 assert.deepEqual([normal.writes,normal.engineCycles,normal.dispatchCalls,normal.batchedReads],[6,16,8,26]);
 assert.deepEqual([fourSets.writes,fourSets.engineCycles,fourSets.dispatchCalls,fourSets.batchedReads],[4,10,4,24]);
 for(const r of [missingUI,missingActive]){
  assert.equal(r.requests,0);assert.deepEqual(r.plan,{PREFLIGHT_HELD:4,CATEGORY_REVIEW:2});
 }
 assert.equal(unresolved.plan.INCOMPLETE_QUESTION_SET,1);assert.equal(unresolved.assignmentsMatch,true);assert.equal(unresolved.sets.length,3);
 assert.equal(cases.holdSet.plan.USER_SKIPPED,1);assert.deepEqual(cases.holdSet.sets,[20,20,20]);assert.equal(cases.holdSet.assignmentsMatch,true);
 assert.equal(analyze.writes,0);assert.equal(analyze.plan.READY,6);
 assert.equal(lost.result.NETWORK_UNCERTAIN,1);assert.equal(lost.writes,3);assert.equal(lost.sets.length,1);
 assert.equal(http409.result.HTTP_409,4);assert.equal(http409.sets.length,0);
 assert.equal(drift.result.STALE_QUESTION_DEPENDENCY,1);assert.equal(drift.sets.length,3);
 assert.equal(activate.active,4);assert.equal(normal.active,0);
 assert.equal(rateLimit.result.HTTP_429,1);assert.equal(rateLimit.requests,1);
 assert.equal(rerun.writes,rerun.firstRunWrites);assert.equal(rerun.plan.EXISTING_VERIFIED,6);
 assert.equal(appeared.result.DUPLICATE_CONFLICT,1);assert.equal(appeared.writes,5);
 assert.equal(reload.cold,2);assert.equal(reload.writes,6);assert.equal(reload.engineCycles,17);
 fs.writeFileSync(path.join(__dirname,'../results/acceptance.json'),JSON.stringify(results,null,2)+'\n');
})().catch(err=>{console.error(String(err),err.stack?.split('\n').filter(x=>x.length<200).slice(-8));process.exitCode=1});