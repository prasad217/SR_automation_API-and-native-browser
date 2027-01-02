const U=require('../src/universal.js'),F=require('./synthetic-server.cjs'),assert=require('node:assert/strict');
const n=1000,values=Array.from({length:n},(_,i)=>({label:'ABC Limited',id:'srv'+i,externalCode:String(i+1001),archived:false}));
const book=F.workbook([F.table('Access Groups',['Access Group Name','Description','Company ID','Company Name'],values.map((v,i)=>['Group '+i,'Demo',v.externalCode,v.label]))]);
const m=U.parseWorkbook(book),inv={sets:[],groups:[],questions:[],publicGroupOrg:[{id:'co',criteriaKey:'co',active:true,label:'Company Name',values}]};
const s={modules:['access_groups'],mode:'Create',tenantId:'demo',publicApi:true,apiAuthorized:true,interactiveResolution:true};
assert.equal(U.resolutionPlan(m,inv,s).tasks.length,0);
const p=U.plan(m,inv,s);assert.equal(p.ops.length,n);
for(const op of p.ops){assert.equal(op.status,'READY');assert.deepEqual(op.expected.criteria.include[0].co.values,['srv'+op.name.split(' ')[1]])}
console.log('PASS 1000 synthetic access groups, one repeated label, 1000 distinct codes, exact ID selection and 0 mapping prompts. Planning only.');
