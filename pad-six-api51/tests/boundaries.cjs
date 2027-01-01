// Exercise packaged code with a visible synthetic tenant and mock XMLHttpRequest only.
'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),{JSDOM}=require('jsdom');
const read=name=>fs.readFileSync(path.join(__dirname,'../runtime',name),'utf8').replaceAll('\r','');
const transfer=read('LibraryLookupEngine_LibraryPacketJson.ps1');
const fn=transfer.slice(transfer.indexOf('async function SRCollectReads'),transfer.indexOf("if(typeof module!=="));
const collect=new Function(fn+'\nreturn SRCollectReads')();
const library=read('LibraryLookupEngine.js');
const adapter=library.slice(library.indexOf('/* PAD adapter:'),library.lastIndexOf('function decode(s)'));
const req={method:'GET',path:'/settings/api/screening-questions',tag:'question-inventory',body:null,transport:'browser',write:false,internalApproved:true,tenantId:'mock123'};
const make=()=>({runId:'mock',settings:{tenantId:'mock123',modules:['question_sets'],internalApproved:true},trace:[]});
const next=(f,r=req)=>({kind:'REQUEST',request:r,frame:f});
function fixture(){
 const dom=new JSDOM('<body><b>DEV (mock123)</b></body>',{url:'https://www.smartrecruiters.com/settings/screening-questions/library',runScripts:'outside-only'});
 const w=dom.window;
 w.HTMLElement.prototype.getClientRects=()=>[{}];
 w.eval(adapter);
 let calls=0;
 w.XMLHttpRequest=class{
  open(method,url){assert.equal(method,'GET');this.responseURL=w.location.origin+url}
  setRequestHeader(){} getResponseHeader(){return null}
  send(){calls++;setTimeout(()=>{this.status=200;this.responseText='[{"id":"a"},{"id":"b"},{"id":"a"}]';this.onload()},2)}
 };
 return {w,requests:()=>calls};
}
test('async XHR polling sends one GET and stops before a write',async()=>{
 const {w,requests}=fixture();
 try{
  const f=make(),step=await collect(f,f=>next(f,f.trace.length?{...req,method:'POST',write:true}:req),w.SRBrowser.dispatch,'async',w);
  assert.equal(step.request.method,'POST');assert.equal(requests(),1);assert.equal(f.trace[0].response.body.length,3);assert.equal(Object.keys(w.__SRRequests).length,0);
 }finally{w.close()}
});
test('tenant mismatch refuses the GET before network',async()=>{
 const {w,requests}=fixture();
 try{
  w.document.querySelector('b').textContent='DEV (other)';
  const f=make();await collect(f,f=>next(f),w.SRBrowser.dispatch,'guard',w);
  assert.equal(requests(),0);assert.equal(f.trace[0].response.status,403);
 }finally{w.close()}
});
test('grouping never absorbs writes, UI operations, public transport or changed identities',async()=>{
 for(const change of [{write:true},{method:'POST'},{method:'UI'},{method:'LOOKUP'},{body:{}},{transport:'public'},{tenantId:'other'},{target:{label:'other'}},{internalApproved:false}]){
  const f=make();let calls=0;
  const step=await collect(f,f=>next(f,{...req,...change}),()=>{calls++;return {status:401}},'no');
  assert.equal(step.kind,'REQUEST');assert.equal(calls,0);
 }
});
test('mixed-module or unauthorized plans return to the dispatcher',async()=>{
 for(const change of [{modules:[]},{modules:['question_sets','access_groups']},{internalApproved:false}]){
  const f=make();Object.assign(f.settings,change);
  await collect(f,f=>next(f),()=>assert.fail('unapproved GET'),'no');
 }
});
test('duplicate IDs remain ambiguous when filtering dependencies',async()=>{
 const f=make(),r={...req,tag:'pre-set-question-dependencies',dependencyIds:['a']};
 await collect(f,f=>f.trace.length?{kind:'APPROVAL',frame:f}:next(f,r),()=>({status:200,body:{content:[{id:'a'},{id:'b'},{id:'a'}]}}),'ids');
 assert.deepEqual(f.trace[0].response.body.content,[{id:'a'},{id:'a'}]);
});
test('at most twelve GETs per cycle',async()=>{
 const f=make();await collect(f,f=>next(f),()=>({status:200,body:[]}), 'limit');assert.equal(f.trace.length,12);
});
test('an HTTP failure stops the read group',async()=>{
 const f=make();await collect(f,f=>next(f),()=>({status:429}),'limit');assert.equal(f.trace.length,1);
});
test('uncertain writes retain their trace and receipt identity',async()=>{
 const f=make(),nonce='a'.repeat(32);f.trace.push({nonce,request:{write:true},response:{status:0}});
 const result=await collect(f,frame=>({kind:'OUTCOME',frame,outcome:{status:'WRITE_UNCONFIRMED',halt:true}}),()=>assert.fail(),'recovery');
 assert.equal(f.trace.length,1);assert.deepEqual(result.writeReceipts,[nonce]);
});
