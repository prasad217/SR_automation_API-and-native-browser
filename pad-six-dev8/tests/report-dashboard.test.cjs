'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),{JSDOM}=require('jsdom');
const html=fs.readFileSync(path.join(__dirname,'../src/dashboard.html'),'utf8');
const records=[
 {name:'Conflict',module:'question_sets',status:'DUPLICATE_SKIPPED',code:'DUPLICATE_ASSIGNMENT_CONFLICT'},
 {name:'Exact duplicate',module:'question_sets',status:'DUPLICATE_SKIPPED',code:'DUPLICATE_ORG_ASSIGNMENT'},
 {name:'Saved but inactive',module:'question_sets',status:'ACTIVATION_FAILED',details:{creationStatus:'CREATED'}},
 {name:'Verified',module:'question_sets',status:'CREATED_VERIFIED',details:{creationStatus:'CREATED',notices:[{category:'INACTIVE_ORG_OVERLAP'},{category:'REDUNDANT_ASSIGNMENT'}]}}
];
for(const withSummary of [false,true])test('report dashboard distinguishes conflicts, activation failure and deduplication '+(withSummary?'with persisted summary':'with fallback'),()=>{
 const state={records,errors:[],startedAt:'2026-01-01T00:00:00Z',finishedAt:'2026-01-01T00:01:00Z',total:records.length};
 if(withSummary)state.summary={created:2,conflicts:1,failed:1,unconfirmed:0,redundantAssignmentsDeduplicated:1};
 const dom=new JSDOM(html.replace('__SR_DATA_B64__',Buffer.from(JSON.stringify(state)).toString('base64')),{runScripts:'dangerously',beforeParse(w){w.TextDecoder=TextDecoder;}});
 try{
  const doc=dom.window.document;assert.equal(doc.getElementById('errors').textContent,'');
  const cards=Object.fromEntries(Array.from(doc.querySelectorAll('#cards .card'),c=>[c.firstChild.textContent,c.querySelector('strong').textContent]));
  assert.equal(cards['Created (incl. inactive)'],'2');assert.equal(cards['Conflicts'],'1');
  assert.equal(cards['Duplicates skipped'],'2');assert.equal(cards['Activation failures'],'1');
  assert.equal(cards['Deduplicated assignments'],'1');assert.equal(cards['Failures / unconfirmed'],'1');
 }finally{dom.window.close();}
});
