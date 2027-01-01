const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),{JSDOM}=require('jsdom');
const html=fs.readFileSync(path.join(__dirname,'../src/operation-selector.html'),'utf8');
test('bulk selector displays safe preview, requires typed company, approves once and dispatches multiple waves',async()=>{
 const calls=[];let state='PREVIEW',step=0;
 const plan=()=>({id:'mock-batch',company:'fixture',companyName:'Mock DEV',status:state,steps:[1,2].map(n=>({id:'s'+n,source:{row:n+1},request:{kind:'departments',mode:'Create',label:'Mock '+n},review:{method:'POST',path:'/configuration/departments',body:{label:'Mock '+n}},state:n<=step?'VERIFIED':'PENDING'}))});
 const dom=new JSDOM(html,{url:'http://127.0.0.1:4567/run/test',runScripts:'dangerously',beforeParse(w){
  w.URL.createObjectURL=()=> 'blob:local-test';w.URL.revokeObjectURL=()=>{};
  w.FileReader=class{readAsDataURL(){this.result='data:application/octet-stream;base64,UEsDBA==';this.onload();}};
  w.fetch=async(url,opts)=>{const x=JSON.parse(opts.body);calls.push(x);let result={ok:true};
   if(x.action==='connect')result.company={id:'fixture',name:'Mock DEV'};
   else if(x.action==='bulkPreview'){state='PREVIEW';result.plan=plan();if(x.execute)result.ticket='approved-preview';}
   else if(x.action==='bulkApprove'){state='APPROVED';result.plan=plan();}
   else if(x.action==='bulkStep'){step++;state=step===2?'COMPLETE':'APPROVED';if(step===1&&x.compact)result.delta={id:'mock-batch',steps:[plan().steps[0]]};else result.plan=plan();}
   return {ok:true,json:async()=>result};
  };
 }});
 try{
  const $=id=>dom.window.document.getElementById(id);
  $('openApi').click();await $('connect').onclick();
  Object.defineProperty($('workbook'),'files',{value:[{name:'synthetic.xlsx',size:4}]});
  await $('bulkPreview').onclick();assert.equal($('bulkApprove').disabled,true);assert.equal(calls.at(-1).execute,false);
  $('bulkExecute').checked=true;$('bulkExecute').dispatchEvent(new dom.window.Event('change'));
  await $('bulkPreview').onclick();assert.equal($('bulkApprove').disabled,true);
  $('bulkConfirm').value='fixture';$('bulkConfirm').dispatchEvent(new dom.window.Event('input'));
  assert.equal($('bulkApprove').disabled,false);
  assert.match($('bulkRows').textContent,/POST \/configuration\/departments/);
  $('batchSearch').value='Mock 1';$('batchSearch').oninput();
  assert.equal($('bulkApprove').disabled,true);assert.match($('batchMatch').textContent,/1 of 2/);
  await $('bulkApprove').onclick();assert.equal(calls.filter(x=>x.action==='bulkApprove').length,0);
  $('batchSearch').value='';$('batchSearch').oninput();assert.equal($('bulkApprove').disabled,false);
  await $('bulkApprove').onclick();assert.equal($('bulkRun').disabled,false);
  await $('bulkRun').onclick();
  assert.equal(calls.filter(x=>x.action==='bulkApprove').length,1);
  assert.equal(calls.filter(x=>x.action==='bulkStep').length,2);
  assert.match($('bulkCounts').textContent,/VERIFIED: 2/);
  assert.match($('bulkStatus').textContent,/COMPLETE/);
  assert.equal($('bulkExport').hidden,false);
 }finally{dom.window.close();}
});
