'use strict';
const {performance}=require('node:perf_hooks');
const path=require('node:path');
const results=[];
for(const folder of process.argv.slice(2)){
 const U=require(path.resolve(folder,'src/universal.js'));
 for(const duplicates of [false,true]){
 const count=1000,questions=[],questionDirectory=[],assignments=[];
 for(let i=0;i<count;i++){
  const name='Key '+i,text='Exact wording '+i;
  const q={name,label:text,id:'correct'+i,scope:'ORG_SPECIFIC',type:'text'};
  if(duplicates)questions.push({...q,id:'wrong'+i,label:'Other wording '+i});
  questions.push(q);questionDirectory.push({name,text});
  assignments.push({source:{sheet:'Sets',row:i+2},data:{title:name}});
 }
 const times=[];let prompts,correct;
 for(let r=0;r<9;r++){
  const rows=structuredClone(assignments),model={questionDirectory,objects:[{name:'Example',module:'question_sets',assignments:rows,data:{}}]};
  const t=performance.now(),page=U.resolutionPlan(model,{questions,sets:[]},{modules:['question_sets'],mode:'Analyze'});
  if(r>1)times.push(performance.now()-t);
  prompts=page.tasks.length;correct=rows.filter((a,i)=>a.data.recordId==='correct'+i).length;
 }
 results.push({folder,duplicates,count,prompts,explicitCorrectIDs:correct,medianMs:+times.sort((a,b)=>a-b)[3].toFixed(2)});
 }
}
console.log(JSON.stringify(results,null,2))
