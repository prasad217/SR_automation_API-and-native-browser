const test=require('node:test'),assert=require('node:assert/strict'),U=require('../src/universal.js'),F=require('./synthetic-server.cjs');
function actual(masters, id='', wording=''){
 const master=F.table('Screening Questions',F.QHEAD,masters.map(t=>['Same Name',t,'Information Text','No','Custom','','','']));
 const sets=F.table('Screening Question Sets',['Screening Question Set Name','Screening Question Name','Job Ad Type','Required','Question ID','Question Text'],[['Bundle','Same Name','Public','Yes',id,wording]]);
 const model=U.parseWorkbook(F.workbook([master,sets]));
 const inv={questions:[{name:'Same Name',id:'id1',label:'First wording?',type:'info',scope:'ORG_SPECIFIC',diversity:false},{name:'Same Name',id:'id2',label:'Second wording?',type:'info',scope:'ORG_SPECIFIC',diversity:false}],sets:[],org:[]};
 const settings={mode:'Create',modules:['question_sets'],interactiveResolution:true};
 const resolution=U.resolutionPlan(model,inv,settings);
 const obj=model.objects.find(o=>o.module==='question_sets');
 const plan=U.plan(model,inv,settings);
 return {obj, resolution, plan};
}
test('repeated equivalent master rows select correct identity',()=>{const x=actual(['Second wording?','Second wording?']);assert.equal(x.resolution.tasks.length,0);assert.equal(x.obj.assignments[0].data.recordId,'id2');assert.equal(x.plan.ops[0].status,'READY');});
test('repeated equivalent master rows reject incorrect explicit ID in actual plan',()=>{const x=actual(['Second wording?','Second wording?'],'id1');assert.equal(x.plan.ops[0].status,'REVIEW_REQUIRED');assert.equal(x.plan.ops[0].code,'ASSIGNMENT_ID_MISMATCH');});
test('distinct viable master identities remain genuinely ambiguous',()=>{const x=actual(['First wording?','Second wording?']);assert.equal(x.resolution.tasks.length,1);assert.equal(x.plan.ops[0].status,'REVIEW_REQUIRED');});
test('distinct masters with independent assignment wording bind unique compatible record',()=>{const x=actual(['First wording?','Second wording?'],'','Second wording?');assert.equal(x.obj.assignments[0].data.recordId,'id2');assert.equal(x.resolution.tasks.length,0);});

test('manual picker cannot select a library ID conflicting with every viable master',()=>{
 const a={source:{sheet:'Sets',row:4},data:{title:'Same Name'}};
 const model={objects:[{module:'question_sets',name:'Set',assignments:[a],data:{}}],questionDirectory:[{name:'Same Name',text:'First?'},{name:'Same Name',text:'Second?'}]};
 const inv={questions:['First?','Second?','Unrelated?'].map((label,i)=>({name:'Same Name',id:'id'+i,label,type:'info',scope:'ORG_SPECIFIC'})),sets:[],org:[]};
 const settings={mode:'Analyze',modules:['question_sets']};
 const shown=U.resolutionPlan(model,inv,settings);
 assert.deepEqual(shown.tasks[0].suggestions,[0,1]);
 assert.throws(()=>U.resolutionPlan(model,inv,settings,['live:2'],shown),e=>e.code==='RESOLUTION_INVALID');
});
