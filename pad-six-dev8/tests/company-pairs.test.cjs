'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),U=require('../src/universal.js'),F=require('./synthetic-server.cjs');
const label='ABC Limited',settings={modules:['access_groups'],mode:'Create',tenantId:'demo',publicApi:true,apiAuthorized:true,interactiveResolution:true};
const base=[{id:'srv-a',externalCode:'1001',label,archived:false},{id:'srv-b',externalCode:'1002',label,archived:false}];
function example(ids='1001',names=label,values=base,fieldLabel='Company Name',head='Company ID'){
 const m=U.parseWorkbook(F.workbook([F.table('Access Groups',['Access Group Name','Description',head,'Company Name'],[['Demo Team','Scoped demo',ids,names]])]));
 const inv={sets:[],groups:[],questions:[],publicGroupOrg:[{id:'co',criteriaKey:'co',active:true,label:fieldLabel,values}]};
 const tasks=U.resolutionPlan(m,inv,settings).tasks;
 assert.equal(tasks.length,0,'unexpected manual assignment');
 return U.plan(m,inv,settings).ops[0];
}
for(const f of ['Company','Company Name']){
 test(f+' pairs two otherwise identical display names using codes',()=>{
  const op=example('1001;1002',label+';'+label,base,f);
  assert.equal(op.status,'READY');assert.deepEqual(op.expected.criteria.include[0].co.values,['srv-a','srv-b']);
  assert.deepEqual(op.criteriaResolution[0].matches.map(v=>v.matchedBy),[['externalCode'],['externalCode']]);
 });
 test(f+' exact IDs still resolve without a code',()=>{
  const op=example('1002',label,base.map(x=>({id:x.externalCode,label,archived:false})),f);
  assert.deepEqual(op.expected.criteria.include[0].co.values,['1002']);
 });
 test(f+' Company Code no repeated prompt',()=>assert.equal(example('1001',label,base,f,'Company Code').status,'READY'));
}
test('Different ID and code hits block automatic assignment',()=>assert.equal(example('1001',label,[...base,{id:'1001',label}]).code,'ORG_VALUE_REVIEW'));
test('One record matching its own ID and code counts once',()=>assert.equal(example('1001',label,[{id:'1001',label,code:'1001'}]).status,'READY'));
test('Name mismatch blocked',()=>assert.equal(example('1001','Other').code,'ORG_NAME_CODE_CONFLICT'));
test('Misaligned lists blocked',()=>assert.equal(example('1001;1002',label).code,'ORG_NAME_CODE_CONFLICT'));
test('No fuzzy code repair',()=>assert.equal(example('01001').code,'ORG_VALUE_REVIEW'));
test('Unknown ID cannot bind through a label',()=>assert.equal(example('ABC Limited').code,'ORG_VALUE_REVIEW'));
test('Explicit ID heading has no code fallback',()=>assert.equal(example('1002',label,base,'Company Name','Company Name [ID]').code,'ORG_VALUE_REVIEW'));
test('Archived value cannot match',()=>assert.equal(example('1001',label,[{...base[0],archived:true}]).code,'ORG_VALUE_REVIEW'));
test('No repeated ID in payload',()=>assert.equal(example('1002;1002',label+';'+label).code,'ORG_VALUE_REVIEW'));
test('A different active value cannot reuse the same code',()=>assert.equal(example('1001',label,[...base,{id:'a3',code:'1001',label}]).code,'ORG_VALUE_REVIEW'));
