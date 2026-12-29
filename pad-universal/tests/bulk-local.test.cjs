const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),os=require('node:os'),path=require('node:path'),{spawn}=require('node:child_process');
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
test('real localhost selector: preview, explicit company approval, durable wave, resume authorization and complete', {timeout:30000},async()=>{
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'api4-local-')),ready=path.join(dir,'ready');
 const child=spawn(process.env.SR_TEST_PWSH||'pwsh',['-NoProfile','-File',path.join(__dirname,'bulk-local-server.ps1'),ready,dir],{stdio:['ignore','ignore','pipe']});
 let stderr='';child.stderr.on('data',d=>stderr+=d);
 try{
  for(let i=0;i<100&&!fs.existsSync(ready);i++)await sleep(50);
  assert.ok(fs.existsSync(ready),stderr);const url=fs.readFileSync(ready,'utf8'),origin=new URL(url).origin;
  const html=await (await fetch(url)).text(),csrf=html.match(/csrf='([a-f0-9]{64})'/)[1];
  async function post(action,data={}){
   const r=await fetch(url,{method:'POST',headers:{Origin:origin,'Content-Type':'application/json'},body:JSON.stringify({csrf,action,apiCompany:'fixture',...data})});
   return {status:r.status,...await r.json()};
  }
  assert.equal((await post('connect',{authMode:'key',apiKey:'mock-synthetic-key-only'})).company.id,'fixture');
  const inputs={sheet:'API Bulk',headerRow:1,workers:1,workbook:'mock'};
  let r=await post('bulkPreview',{...inputs,execute:false});assert.equal(r.plan.steps.length,2);assert.equal(r.ticket,undefined);
  assert.equal((await post('bulkApprove',{confirm:'fixture',ticket:'fake'})).status,400);
  r=await post('bulkPreview',{...inputs,execute:true});assert.ok(r.ticket,r.message);
  assert.equal((await post('bulkApprove',{confirm:'not-fixture',ticket:r.ticket})).status,400);
  r=await post('bulkApprove',{confirm:'fixture',ticket:r.ticket});assert.equal(r.plan.status,'APPROVED');
  const runId=r.plan.id;
  r=await post('bulkStep',{confirm:'fixture',runId,compact:true});assert.equal(r.plan,undefined);assert.equal(r.delta.steps.length,1);assert.equal(r.delta.steps[0].state,'VERIFIED');
  // Reconnect clears prior in-memory approval. Reload alone does not authorize continuation.
  await post('connect',{authMode:'key',apiKey:'mock-synthetic-key-only'});
  r=await post('bulkStatus');assert.equal(r.plan.id,runId);
  assert.equal((await post('bulkStep',{confirm:'fixture',runId})).status,400);
  assert.equal((await post('bulkResume',{confirm:'fixture',runId,stopped:false})).status,400);
  r=await post('bulkResume',{confirm:'fixture',runId,stopped:true});assert.equal(r.status,200);
  r=await post('bulkStep',{confirm:'fixture',runId});assert.equal(r.plan.status,'COMPLETE');assert.equal(r.plan.steps.filter(x=>x.state==='VERIFIED').length,2);
  const disk=fs.readFileSync(path.join(dir,'SR_Universal','ConfigReviews','fixture.bulk.json'),'utf8');assert.ok(!disk.includes('mock-synthetic-key-only'));
  await post('cancel');
 }finally{child.kill();await sleep(100);fs.rmSync(dir,{recursive:true,force:true});}
});
