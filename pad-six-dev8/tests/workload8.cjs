const {book,fake,run,config}=require('./six-fixture.cjs'),F=require('./synthetic-server.cjs'),assert=require('node:assert/strict');
async function bench(groupLookups,count){
 const w=book();
 w.sheets.push(F.table('Job Specific Questions',F.QHEAD,Array.from({length:count},(_,i)=>['New Job '+i,'Synthetic job wording '+i+'?','Free Text','','Custom','','Small',''])));
 const settings={...config(),modules:['screening_questions','job_specific_questions','question_sets'],policy:{groupLookups},localPreflight:true};
 const s=fake(1000);
 try{
  const o=await run(s,{workbook:w,settings});
  const tags={};for(const q of o.logs)tags[q.tag.split(':')[0]]=(tags[q.tag.split(':')[0]]||0)+1;
  console.log(JSON.stringify({groupLookups,jobs:count,cycles:o.cycles,external:o.external,requests:o.requests,batched:o.batched,writes:o.writes,verified:o.outcomes.filter(r=>r.status==='CREATED_VERIFIED').length,bytes:o.bytes,tags}));
  assert.equal(o.writes,6+count,JSON.stringify(o.plan));assert.equal(o.outcomes.filter(r=>r.status==='CREATED_VERIFIED').length,6+count);
  return o;
 }finally{s.clean()}
}
(async()=>{for(const n of [8,18]){const a=await bench(false,n),b=await bench(true,n);assert.deepEqual(a.logs.map(q=>[q.method,q.tag,q.write]),b.logs.map(q=>[q.method,q.tag,q.write]));assert(b.cycles<a.cycles)}})().catch(e=>{console.error(e);process.exitCode=1});
