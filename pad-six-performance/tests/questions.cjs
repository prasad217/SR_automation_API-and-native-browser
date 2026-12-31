'use strict';
const F=require(process.env.FIXTURE||'../../pad-universal/tests/synthetic-server.cjs');
const vm=require('vm'),fs=require('fs'),os=require('os'),path=require('path'),assert=require('node:assert/strict');
const js=fs.readFileSync(process.env.PLANNER||path.join(__dirname,'../scratch/SR_Universal/Runtime/v1.4.6-api4.4/LibraryLookupEngine.js'),'utf8');
const env={structuredClone};
vm.runInNewContext(js.slice(js.indexOf('/* SR Universal runtime'),js.indexOf('window.__SRBuild=')),env);
const B=env.SRBridge;
function fixture(category){
 const rows=[1,2].map(i=>['New'+i,'Sample '+i,'Info','No',category,'','','']);
 return F.frame(F.workbook([F.table('Screening Questions',F.QHEAD,rows,3),
 F.table('Screening Question Sets',['Set Name','Question Name','Job Ad Type','Org Field: Country','Required','Active'],Array.from({length:4},(_,i)=>['Set '+i,'New'+(1+i%2),'Public','Fixtureland '+i,'No','No']))]),{...F.settings(),modules:['screening_questions','question_sets'],interactiveResolution:true});
}
if(!process.env.PLANNER){
const incorrect=B.tick(fixture(''));
assert.equal(incorrect.kind,'REQUEST');
assert.deepEqual(Array.from(incorrect.categoryRows),[4,5]);
B.clear();
}
const temp=fs.mkdtempSync(path.join(os.tmpdir(),'test-questions-'));
try{
 const server=new F.SyntheticServer(temp);
 for(let i=0;i<1000;i++)server.state.questions.push(server.question({name:'Q'+i,text:'Sample old '+i,type:'info',scope:'library'}));
 const start=performance.now();let planMs,cycles=0;
 let f=fixture('Custom'),done=false,approve=0,records=0;
 for(let i=0;i<80;i++){
  cycles++;const t=B.tick(structuredClone(f));f=structuredClone(t.frame);
  if(t.kind==='REQUEST'){
   if(t.request.write)assert.equal(approve,1);
   f.trace.push({request:t.request,response:server.handle(t.request)});
  }else if(t.kind==='APPROVAL'){
   planMs=performance.now()-start;
   assert.equal(f.phase,'APPROVAL');
   assert(f.plan.ops.every(x=>x.status==='READY'));
   approve++;f.phase='EXECUTE';f.approvedFingerprint=f.plan.fingerprint;f.trace=[];f=B.compact(f);
  }else if(t.kind==='OUTCOME'){
   assert.equal(t.outcome.status,'CREATED_VERIFIED',JSON.stringify(t.outcome));records++;f.cursor++;f.trace=[];
  }else if(t.kind==='COMPLETE'){done=true;break}
  else throw Error(JSON.stringify(t.error));
 }
 assert(done);assert.equal(approve,1);assert.equal(records,6);
 assert.equal(server.state.questions.length,1002);assert.equal(server.state.sets.length,4);
 assert(server.state.sets.every((s,i)=>!s.active&&s.questions[0].name==='New'+(1+i%2)));
 assert.equal(server.log.filter(q=>q.write).length,6);
 console.log({cycles,requests:server.log.length,planMs,elapsedMs:performance.now()-start});
 console.log('PASS two verified new questions, four verified inactive sets with exact IDs and one simulated approval');
}finally{fs.rmSync(temp,{recursive:true,force:true})}
