'use strict';
const os=require('node:os'),fs=require('node:fs'),path=require('node:path'),F=require('./synthetic-server.cjs');
const U=require('../src/universal.js'),B=require('../src/runtime-bridge.js'),collect=require('../src/read-batch.js');
const config=()=>({...F.settings(),modules:['screening_questions','question_sets'],interactiveResolution:true,requireCompleteSets:true});
function book({active=false,invalid=false,withoutQuestions=false}={}){
 const sets=Array.from({length:4},(_,i)=>F.table('Set '+i,['Set Name','Question Name','Job Ad Type','Org Field: Country','Required','Active'],Array.from({length:20},(_,j)=>['Set '+i,j===0?'New A':j===1?'New B':'Fixture '+(i*20+j),'Public','Fixtureland '+i,'Yes',active?'Yes':'No'])));
 return F.workbook([...(withoutQuestions?[]:[F.table('Screening Questions',F.QHEAD,['A','B'].map(n=>['New '+n,'New '+n+'?','Information Text','No',invalid?'Unknown':'Custom','','','']))]),...sets])
}
function fake(count=1000){
 const d=fs.mkdtempSync(path.join(os.tmpdir(),'six-')),s=new F.SyntheticServer(d);
 s.clean=()=>fs.rmSync(d,{recursive:true,force:true});
 for(let i=0;i<count;i++)s.state.questions.push(s.question({name:'Fixture '+i,text:'Synthetic question '+i+'?',type:'info',scope:'library'}));
 return s;
}
async function run(s,opts={}){
 const tick=f=>B.tick(f,opts.engine||U);B.clear();
 let f=F.frame(opts.workbook||book(opts),{...config(),...(opts.settings||{})});f.version='1.5.1-dev8.1';
 const outcomes=[],logs=[],plan=[];let prompts=0,bytes=0,batched=0,external=0,cycles=0;
 const dispatch=q=>{logs.push(q);const v=opts.intercept?.(q,s)??s.handle(q);return v.drop?{status:0,body:{}}:v;};
 for(;cycles<160;){
  cycles++;
  const step=opts.single?tick(f):await collect(f,tick,dispatch,String(cycles));
  bytes+=Buffer.byteLength(JSON.stringify(step));batched+=step.readTimings?.length||0;
  f=structuredClone(step.frame);
  if(step.kind==='REQUEST'){external++;f.trace.push({request:step.request,response:dispatch(step.request)});continue}
  if(step.kind==='APPROVAL'){
   if(f.phase==='RESOLVE'){
    prompts+=f.resolution.tasks.length;
    f.choices=f.resolution.tasks.map(t=>opts.choice||'skip');
    if(opts.inspect)console.log('task',f.resolution.tasks[0],f.resolution.creates?.slice(0,2));
    continue;
   }
   plan.push(...f.plan.ops.map(o=>[o.name,o.status,o.code]));
   if(f.settings.mode==='Analyze')break;
   f.phase='EXECUTE';f.approvedFingerprint=f.plan.fingerprint;f.trace=[];f.cursor=0;continue;
  }
  if(step.kind==='OUTCOME'){outcomes.push(step.outcome);
   if(step.outcome.halt||step.outcome.status==='WRITE_UNCONFIRMED')break;
   f.cursor++;f.trace=[];f.reconcile=false;continue;
  }
  if(step.kind==='COMPLETE')break;
  throw Error(JSON.stringify(step.error||step.kind))
 }
 if(cycles>=160)throw Error('Exceeded fixture bound');
 return {plan,cycles,bytes,batched,external,prompts,writes:logs.filter(r=>r.write).length,requests:logs.length,status:outcomes.map(o=>[o.status,o.code]),logs,outcomes};
}
module.exports={fake,run,book,config};
if(require.main===module)(async()=>{for(const opts of [{inspect:true},{invalid:true},{active:true}]){
 const s=fake();try{const {outcomes,logs,...r}=await run(s,opts);console.log(r,logs.map(q=>q.tag).join(' / '),outcomes.filter(x=>x.code)[0]?.message)}finally{s.clean()}
}})()