'use strict';
// Offline only. Load the actual embedded engine and the repository's synthetic tenant.
const fs=require('node:fs'),vm=require('node:vm'),os=require('node:os'),path=require('node:path'),z=require('node:zlib'),assert=require('node:assert/strict');
const F=require('../pad-universal/tests/synthetic-server.cjs');
const file=path.join(__dirname,'SR_Universal/Runtime/v1.4.5-api4.3/LibraryLookupEngine.js');
const js=fs.readFileSync(file,'utf8'),ctx={};ctx.window=ctx;
vm.runInNewContext(js.slice(js.indexOf('/* SR Universal runtime'),js.indexOf('window.__SRBuild=')),ctx);
const U=ctx.SRUniversal,B=ctx.SRBridge;
function run(n,active,varied){
 const digest=i=>require('node:crypto').createHash('sha256').update(String(i)).digest('hex');
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'profile-'));
 try{
 const s=new F.SyntheticServer(dir);
 for(let i=0;i<n;i++)s.state.questions.push(s.question({name:'Existing '+i,text:varied?digest(i)+digest(-i):'Synthetic example '+i+'?',type:'info',scope:'library'}));
 const references=Array.from({length:20},(_,i)=>({data:{title:'Existing '+i}}));
 const start=performance.now();
 for(let i=0;i<4;i++)assert.equal(U.resolveSetReferences({assignments:references},s.state).assignments.length,20);
 const matchMs=+(performance.now()-start).toFixed(2);
 const names=['New A','New B'];
 const book=F.workbook([F.table('Screening Questions',F.QHEAD,names.map(t=>[t,t+'?','Yes/No','No','Custom','','',''])),
 F.table('Screening Question Sets',['Set Name','Question Name','Job Ad Type','Org Field: Country','Required','Active'],Array.from({length:4},(_,i)=>[...names,'Existing 0'].map(t=>['Set '+i,t,'Public','Fixtureland '+i,'No',active?'Yes':'No'])).flat())]);
 const f=F.frame(book,{...F.settings(),modules:['screening_questions','question_sets'],interactiveResolution:true});
 f.version=U.VERSION;
 const tags={},outcomes=[],b64=v=>Buffer.from(JSON.stringify(v)).toString('base64');
 const gzip=x=>z.gzipSync(x).toString('base64');
 const chunks=x=>x.length<=12000?0:Math.ceil(x.length/12000);
 const tickChunks=x=>chunks(b64(x).length>12000?gzip(b64(x)):b64(x));
 let response=0,compressed=0,ticks=0,noEcho=0,done=false;
 for(let i=0;i<300;i++){
 const step=U.tick(f);
 const wire={...step,frame:step.kind==='APPROVAL'?f:B.compact(f)};
 ticks+=tickChunks(wire);
 noEcho+=tickChunks(step.kind==='APPROVAL'?wire:{...wire,frame:{...wire.frame,trace:[]}});
 if(step.kind==='REQUEST'){
 const q=step.request;tags[q.tag]=(tags[q.tag]||0)+1;
 const r=s.handle(q);f.trace.push({request:q,response:r});
 const packed=gzip(JSON.stringify(r));
 assert.equal(z.gunzipSync(Buffer.from(packed,'base64')).toString(),JSON.stringify(r));
 response+=chunks(b64(r));compressed+=Math.min(chunks(b64(r)),chunks(packed));
 }else if(step.kind==='APPROVAL'){
 assert.equal(f.phase,'APPROVAL',JSON.stringify(f.resolution?.tasks||[]).slice(0,250));
 f.phase='EXECUTE';f.approvedFingerprint=f.plan.fingerprint;
 }else if(step.kind==='OUTCOME'){
 const o=step.outcome;outcomes.push([o.status,o.code,o.message]);
 if(o.record&&o.module==='screening_questions'&&o.status==='CREATED_VERIFIED')f.inventory.questions.push(o.record);
 f.cursor++;f.trace=[];
 }else if(step.kind==='COMPLETE'){done=true;break;}else throw Error(JSON.stringify(step.error));
 }
 assert.ok(done);assert.equal(outcomes.length,6);assert.ok(outcomes.every(o=>o[0]==='CREATED_VERIFIED'),JSON.stringify(outcomes));
 assert.equal(tags['question-inventory'],1);assert.equal(tags['write-set'],4);
 assert.equal(tags['pre-set-question-dependencies'],4);assert.equal(tags['pre-activation-question-dependencies']||0,active?4:0);
 return {n,active,varied,matchMs,requests:s.log.length,response,ticks,compressed,noEcho,tags};
 }finally{fs.rmSync(dir,{recursive:true,force:true});}
}
for(const n of [50,1000])for(const active of [false,true])for(const varied of [false,true])console.log(JSON.stringify(run(n,active,varied)));
