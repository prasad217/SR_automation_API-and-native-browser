// Offline only. Exercise the shipped reader, workbook parser, prompt logic, API planner and simulated readback.
const assert=require('node:assert/strict'),cp=require('node:child_process'),path=require('path'),U=require('../src/universal.js');
const {book,settings}=JSON.parse(cp.execFileSync(process.env.SR_TEST_PWSH||'pwsh',['-NoProfile','-NonInteractive','-File',path.join(__dirname,'company-pairs.ps1')],{encoding:'utf8'}).replace(/^\uFEFF/,''));
assert(settings.interactiveResolution&&settings.publicApi&&settings.apiAuthorized);
const groups=[],writes=[],values=['1001','1002'].map((externalCode,i)=>({id:'remote'+(i+1),label:'ABC Limited',externalCode,archived:false}));
let drift=false,wrongRead=false;
function route(method,p,body,tag,transport,write){
 assert.equal(transport,'public');
 const [uri,qs]=p.split('?');
 if(uri==='/configuration/company')return {identifier:'demo',name:'Demo'};
 if(uri==='/configuration/job-properties')return {content:[{id:'co',category:'organization',active:true,label:'Company Name'}],totalFound:1};
 if(uri==='/configuration/job-properties/co/values'){
  const i=new URLSearchParams(qs).has('pageId')?1:0;
  const v=structuredClone(values[i]);if(drift&&tag.startsWith('public-fresh-org')&&i===1)v.id='new';
  return {content:[v],totalFound:2,nextPageId:i?null:'page2'};
 }
 assert(uri.startsWith('/configuration/access-groups'));
 if(method==='GET'&&uri.endsWith('/access-groups'))return {content:groups.map(({id,name,description})=>({id,name,description})),totalFound:groups.length};
 const id=uri.split('/').at(-1);
 if(method==='GET'){
  const g=structuredClone(groups.find(v=>v.id===id));if(wrongRead&&tag==='public-after-detail')g.criteria.include[0].co.values=['other'];return g;
 }
 assert(write&&tag==='public-group-save');writes.push(method);
 const out={id:method==='PUT'?id:'g'+groups.length,...structuredClone(body)};
 if(method==='POST')groups.push(out);else groups[groups.findIndex(v=>v.id===id)]=out;
 return structuredClone(out);
}
function plan(workbook,mode){
 const s={...settings,mode},m=U.parseWorkbook(structuredClone(workbook),s.policy),inv=U.discover(m,s,route);
 assert.equal(m.objects.length,3);assert.equal(U.resolutionPlan(m,inv,s).tasks.length,0);
 return U.plan(m,inv,s).ops.map(op=>({op,execute:()=>U.execute(op,inv,s,route)}));
}
assert.equal(plan(book,'Analyze').length,3);assert.equal(writes.length,0);
const fresh=plan(book,'Create');drift=true;
assert.throws(()=>fresh[1].execute(),e=>e.code==='PUBLIC_ORG_DRIFT');assert.equal(writes.length,0);drift=false;
for(const {op,execute} of plan(book,'Create')){assert.equal(op.status,'READY');assert.equal(execute().status,'CREATED_VERIFIED');}
assert.deepEqual(groups.map(x=>x.criteria.include[0].co.values),[['remote1'],['remote2'],['remote1','remote2']]);
assert(plan(book,'Create').every(x=>x.op.status==='EXISTING_VERIFIED'));
const revised=structuredClone(book),row=revised.sheets[0].rows.find(r=>r.r===4);
row.cells.C.value='1002';row.cells.D.value='ABC Limited';
const changed=plan(revised,'Update').filter(x=>x.op.status==='READY');
assert.equal(changed.length,1);assert.equal(changed[0].execute().status,'UPDATED_VERIFIED');
assert.equal(groups[2].id,'g2');assert.deepEqual(groups[2].criteria.include[0].co.values,['remote2']);
assert.deepEqual(writes,['POST','POST','POST','PUT']);
const verify=plan(book,'Update')[2];wrongRead=true;assert.throws(()=>verify.execute(),e=>e.code==='PUBLIC_GROUP_READBACK');
console.log('PASS XLSX through simulated API. Two pages of values, 3 verified creates, 0 prompts, 0 repeat saves, 1 verified update. Changed ID stopped before save. Incorrect readback rejected.');
