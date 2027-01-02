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
 const skipped=scenario==='partialMix'||scenario.startsWith('missing'),log=[],outcomes=[],plan=[];let prompts=0,choiceCount=0,verifyError;
 const dispatch=q=>{
  log.push(q);
  if(q.tag==='question-inventory'&&scenario==='rateLimit')return {status:429,body:{message:'Rate limited'},retryAfter:'5'};
  if(q.tag==='fresh-set-constraints'&&scenario==='appeared'&&!s.state.sets.length)s.state.sets.push({id:s.id(),active:false,defaultSet:false,name:'Set 0',jobAdType:'PUBLIC',questions:[]});
  if(q.tag==='write-set'&&scenario==='http409')return {status:409,body:{message:'Rejected'}};
  if(q.tag==='write-set'&&scenario==='lost'){s.handle(q);return {status:0,body:{}}}
  if(q.tag==='pre-set-question-dependencies'&&scenario==='drift')s.state.questions[2].deleted=true;
  const comm={'/settings/api/communication-templates/types':['NORMAL_MESSAGE'],'/settings/api/communication-templates':[],'/settings/api/required-merge-fields':{NORMAL_MESSAGE:[]},'/settings/api/communication-templates/languages':[{locale:'en',templateCount:1}]};
  const val=comm[q.path.split('?')[0]];if(val)return {status:200,body:val};
  return s.handle(q);
 };
 try{
  if(only)for(const l of ['A','B'])s.state.questions.push(s.question({name:'New '+l,text:'New '+l+'?',type:'info',scope:'library'}));
  const harness=make(which,dispatch);
  const settings=config();settings.localPreflight=true;if(only)settings.modules=['question_sets'];
  settings.mode='Analyze';if(scenario.endsWith('Comm'))settings.modules.push('communication_templates');if(scenario.endsWith('Job'))settings.modules.push('job_specific_questions');if(scenario.endsWith('Mix'))settings.modules.push('job_specific_questions','communication_templates');
  const input=book({invalid:skipped,withoutQuestions:only,active:scenario==='activate'||scenario==='missingActive'});
  if(scenario==='populatedMix'||scenario==='partialMix'){
   input.sheets.push(F.table('Job Specific Questions',F.QHEAD,[['Extra JS','Extra job question','Information Text','No','Custom','','','']]));
   input.sheets.push(F.table('Communication Templates',['Communication Template Name','Template Type','Locale','Default Language','Email Subject','Email Body','Body Format','Apply to all org fields','Other org fields','Org Field: Country'],[['Mock welcome','NORMAL_MESSAGE','en','Yes','Welcome','Hello','Plain text','No','All','Fixtureland 0']]));
  }
  if(["unresolved","holdSet"].includes(scenario))input.sheets[1].rows[3].cells.B={value:"Unknown",raw:"Unknown"};
  let saved,ctx=F.frame(input,settings);
  ctx.version='1.5.1-dev8.2';ctx.runId='20261230_120000_aaaaaaaa';ctx.runDir='fixture';
  const compact=o=>{const {plan,model,inventory,workbook,choices,resolution,...rest}=o;return {...rest,bridge:true,objectKey:plan?.ops?.[o.cursor]?.key||o.objectKey||'discovery'}};
  let f=compact(ctx); f.contextHash='a'.repeat(64);f.contextFile='fixture.json';
  for(let t=0;t<200;t++){
   if(scenario==="reload"&&t===2)harness.invalidate();
   const step=await harness.engine(f,ctx);ctx=null;f=step.frame;
   if(step.kind==="NEED_CONTEXT"){assert.equal(scenario,"reload"); ctx={...saved,...f};delete ctx.bridge;continue}
   if(step.kind==="REQUEST"){f.trace.push(await harness.send(f,step.request));continue}
   if(step.kind==='APPROVAL'){
    if(f.phase==='RESOLVE'){
     prompts++;choiceCount+=f.resolution.tasks.length;console.log(f.resolution.tasks.map(x=>x.kind));break;
     f.choices=f.resolution.tasks.map(t=>scenario==='unresolved'?'omit':'skip');
     ctx=f;f=compact(ctx);continue;
    }
    plan.push(...f.plan.ops.map(o=>[o.status,o.code]));
    if(settings.mode==='Analyze'||!f.plan.ops.some(o=>o.status==='READY'))break;
    saved=structuredClone(f);f.phase='EXECUTE';f.approvedFingerprint=f.plan.fingerprint;f.cursor=0;f.trace=[];f=compact(f);continue;
   }
   if(step.kind==='OUTCOME'){outcomes.push(step.outcome);if(step.outcome.halt||step.outcome.status==='WRITE_UNCONFIRMED')break;f.cursor++;f.trace=[];f.reconcile=false;continue}
   if(step.kind==='COMPLETE'){
    if(scenario==='rerun' && !harness.metrics.firstRunWrites){
     harness.metrics.firstRunWrites=log.filter(q=>q.write).length;
     ctx=F.frame(structuredClone(input),settings);ctx.version='1.5.1-dev8.2';ctx.runId='20261230_120000_bbbbbbbb';ctx.runDir='fixture2';
     f=compact(ctx);f.contextHash='b'.repeat(64);f.contextFile='fixture2.json';continue;
    }
    break;
   }
   if(step.kind==='ERROR' && scenario==='rateLimit'){outcomes.push(step.error);break}
   throw Error(JSON.stringify(step.error||step.kind))
  }
  const actual=s.state.sets.map(x=>x.questions.length);
  const assignmentsMatch=s.state.sets.every(set=>{
    const i=Number(set.name.split(' ').pop());
    return set.questions.length===20&&set.questions.every((q,j)=>q.name===(j===0?'New A':j===1?'New B':'Fixture '+(i*20+j))&&q.required===true&&q.id===s.state.questions.find(x=>x.name===q.name).id)
  });
  return {which,scenario,requests:log.length,writes:log.filter(q=>q.write).length,...harness.metrics,prompts,choiceCount,plan:counts(plan.map(p=>p[1]||p[0])),result:counts(outcomes.map(o=>o.code||o.status)),sets:actual,assignmentsMatch:actual.length?assignmentsMatch:null,active:s.state.sets.filter(x=>x.active).length,requestTypes:counts(log.map(q=>q.tag))};
 }finally{s.clean()}
}

(async()=>{for(const scenario of ['populatedMix','partialMix','analyze','validJob','validComm','validMix','missingOnly','missingJob','missingComm','missingMix','unresolved']){
 let r=await compare('dev3',scenario);assert.equal(r.writes,0);
 if(scenario.startsWith('missing')){assert.equal(r.requests,0);assert.equal(r.choiceCount,0);assert.deepEqual(r.plan,{CATEGORY_REVIEW:2,PREFLIGHT_HELD:4})}
 else if(scenario==='partialMix'){assert.equal(r.choiceCount,0);assert.deepEqual(r.plan,{CATEGORY_REVIEW:2,PREFLIGHT_HELD:4,READY:2})}
 else if(scenario==='unresolved')assert.equal(r.choiceCount,1);
 else {assert.equal(r.plan.READY,scenario==='populatedMix'?8:6);assert.equal(r.choiceCount,0);assert.ok(r.engineCycles<=7)}
 console.log(scenario,'cycles',r.engineCycles,'dispatches',r.dispatchCalls,'requests',r.requests,'writes',r.writes,'choices',r.choiceCount,'plan',r.plan, 'result',r.result);
}})().catch(e=>{console.error(String(e).slice(0,400));process.exitCode=1});
