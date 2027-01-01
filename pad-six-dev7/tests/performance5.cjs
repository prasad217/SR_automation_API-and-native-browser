// Compare only repeated assembly of four approved sets, with identical fixture records.
const assert=require('node:assert/strict'),path=require('node:path'),{performance}=require('node:perf_hooks');
const {book,fake,config}=require('./six-fixture.cjs');
const U=require('../src/universal.js');
const previous=process.argv[2]?require(path.resolve(process.argv[2])):null;
const s=fake(1000);
try{
 const settings=config(),model=U.parseWorkbook(book(),settings),sets=model.objects.filter(o=>o.module==='question_sets');
 assert.equal(sets.length,4);
 const inv=U.discover(model,settings,(method,path,body,tag)=>s.handle({method,path,body,tag}).body);
 for(const letter of ['A','B'])inv.questions.push(s.question({name:'New '+letter,text:'New '+letter+'?',type:'info',scope:'library'}));
 function assemble(engine){return sets.map(o=>engine.buildSet(o,null,inv))}
 const baseline=assemble(U);
 for(const item of baseline)assert.equal(item.questionAssignments.length,20);
 if(previous)assert.deepEqual(assemble(previous),baseline);
 const runs=previous?[previous,U]:[U],samples=new Map(runs.map(x=>[x,[]]));
 for(let j=0;j<11;j++)for(const v of runs.reverse()){
  let last;const start=performance.now();
  for(let i=0;i<10;i++)last=assemble(v);
  const time=(performance.now()-start)/10;
  if(j>1)samples.get(v).push(time);
  assert.deepEqual(last,baseline);
 }
 for(const [v,t] of samples)console.log(v.VERSION,'median ms per four sets',t.sort((a,b)=>a-b)[4].toFixed(2),'library',inv.questions.length,'assignments',80);
}finally{s.clean()}
