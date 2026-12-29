const test=require('node:test'),assert=require('node:assert/strict'),U=require('../src/universal.js');
const q=(id,label)=>({id,label,name:'Same Name',type:'text',scope:'ORG_SPECIFIC'});
function run(id,questions=[q('1','First wording?'),q('2','Second wording?')],text='Second wording?'){
 const a={data:{title:'Same Name',recordId:id},source:{sheet:'Sets',row:4}};
 const o={module:'question_sets',name:'Set',data:{},assignments:[a]};
 const m={objects:[o],questionDirectory:[{name:'Same Name',text}]};
 const page=U.resolutionPlan(m,{questions,sets:[]},{mode:'Analyze',modules:['question_sets']});
 return {a,o,page};
}
test('master selects ID2 with no picker',()=>{const {a,page}=run();assert.equal(a.data.recordId,'2');assert.equal(page.tasks.length,0)});
test('wrong explicit ID blocks set',()=>assert.equal(run('1').o.validation.code,'ASSIGNMENT_ID_MISMATCH'));
test('normalized whitespace and reversed results',()=>assert.equal(run(null,[q('2','Second  wording?'),q('1','First wording?')]).a.data.recordId,'2'));
test('true ties stay unresolved',()=>assert.equal(run(null,[q('2','Second wording?'),q('1','Second wording?')]).page.tasks.length,1));
test('real parser passes workbook wording through the directory to the picker',()=>{
 const F=require('./synthetic-server.cjs');
 const master=F.table('Screening Questions',F.QHEAD,[['Same Name','Second wording?','Information Text','No','Custom','','','']]);
 const sets=F.table('Screening Question Sets',['Screening Question Set Name','Screening Question Name','Job Ad Type','Required'],[['Bundle','Same Name','Public','Yes']]);
 const model=U.parseWorkbook(F.workbook([master,sets]));
 const inv={questions:[q('1','First wording?'),q('2','Second wording?')].map(x=>({...x,type:model.objects.find(o=>o.module==='screening_questions').type})),sets:[]};
 const out=U.resolutionPlan(model,inv,{mode:'Create',modules:['question_sets']});
 assert.equal(out.tasks.length,0);assert.equal(model.objects.find(o=>o.module==='question_sets').assignments[0].data.recordId,'2');
});
