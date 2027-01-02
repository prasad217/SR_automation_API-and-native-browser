const fs=require('node:fs'),os=require('node:os'),path=require('node:path'),vm=require('node:vm'),z=require('node:zlib'),{spawn}=require('node:child_process'),assert=require('node:assert/strict'),F=require('./synthetic-server.cjs');
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
const root=fs.mkdtempSync(path.join(os.tmpdir(),'sr-roundtrip-')),s=new F.SyntheticServer(root);
const mapped=process.env.SR_TEST_MAPPED==='1',browserID=mapped?'0123456789abcdef01234567':'demo123';
const departments=[],groups=[],templates=[],base='/settings/api/communication-templates',v2='/message-templates-api/v2/message-templates',access='/configuration/access-groups';
function fixture(method,path,body){
 if(method==='POST'&&path==='/configuration/departments')return departments[0]={...body,id:'dep1'};
 if(method==='GET'){
  if(path==='/configuration/departments')return {content:departments,totalFound:departments.length};
  if(path==='/configuration/departments/dep1')return departments[0];
  if(path==='/configuration/job-ad-fields'&&mapped)return {companyId:browserID,fields:{}};
  if(path==='/configuration/company')return {identifier:'demo123',name:'Synthetic'};
  if(path==='/configuration/job-properties')return {content:[{...s.field(),key:'Country',values:undefined}],totalFound:1};
  if(path==='/configuration/job-properties/country/values')return {content:s.field().values.slice(0,2),totalFound:2,nextPageId:null};
  if(path===access)return {content:groups,nextPageId:null};
  if(path===access+'/group1')return groups[0];
  if(path===v2||path===base)return templates;
  if(path===base+'/types')return ['NORMAL_MESSAGE'];
  if(path===base+'/languages')return [{locale:'en',templateCount:1}];
  if(path==='/settings/api/required-merge-fields')return {NORMAL_MESSAGE:[]};
 }
 if(method==='POST'&&path===access||method==='PUT'&&path===access+'/group1')return groups[0]={...body,id:'group1'};
 if(method==='POST'&&path===base){
  const {deletedLocales,...t}=body.template;
  templates.push({template:{...t,id:'email1',companyId:'demo123'},criteria:{id:'criteria1',active:true,companyId:'demo123',refId:'email1',refType:t.type,include:body.criteria.include,exclude:[]},availableLocales:['en'],localesInReview:[]});
  return null;
 }
 if(method==='PUT'&&path===v2+'/email1'){
  templates[0].template.channelContent=body.template.channelContent;
  return templates[0];
 }
 throw Error('Unexpected '+method+' '+path);
}
async function run(mode,expected,writeCount,module='screening_questions'){
 const dir=fs.mkdtempSync(path.join(root,'case-')),p=n=>path.join(dir,n),read=f=>fs.readFileSync(f,'utf8').replace(/^\uFEFF/,'');
 const child=spawn(process.env.SR_TEST_PWSH||'powershell.exe',['-NoProfile','-NonInteractive','-File',path.join(__dirname,'roundtrip.ps1'),dir,p('ready')]);
 let errors='',writes=0;child.stderr.on('data',b=>errors+=b);child.stdout.on('data',b=>errors+=b);
 const exit=new Promise(resolve=>child.once('exit',resolve));
 const deadline=Date.now()+150000;
 async function wait(...names){while(Date.now()<deadline){for(const n of names)if(fs.existsSync(p(n))&&read(p(n)))return n;if(child.exitCode!==null)break;await sleep(25)}throw Error(errors||names.join(','))}
 const send=(n,data)=>{fs.writeFileSync(p(n+'.tmp'),data);fs.renameSync(p(n+'.tmp'),p(n+'.reply'))};
 let seq=1;
 const api=setInterval(()=>{
  const key='api'+seq;
  if(!fs.existsSync(p(key)))return;
  seq++;
  try{
   const {method,path,body}=JSON.parse(read(p(key)));
   if(method!=='GET')assert(++writes<=writeCount);
   send(key,JSON.stringify(fixture(method,path,body?JSON.parse(body):null)));
  }catch(e){errors+=e.stack;child.kill()}
 },15);
 try{
  const url=read(p(await wait('ready')));assert.equal(new URL(url).hostname,'127.0.0.1');
  const html=await(await fetch(url)).text(),csrf=html.match(/csrf='([a-f0-9]{64})'/)[1];
  const unified=['studioOnly','studioMixed'].includes(module);
  const file=unified?'Unified_DEV8.xlsx':({job_specific_questions:'Job_',question_sets:'Set_',communication_templates:'Template_',access_groups:'Group_'}[module]||'')+(mode==='Update'?'02_Update.xlsx':'01_Create.xlsx');
  const workbook=fs.readFileSync(path.join(__dirname,'../samples',file)).toString('base64');
  if(unified||module==='access_groups'||module==='communication_templates'&&mode==='Update'){
   const login=await fetch(url,{method:'POST',headers:{Origin:new URL(url).origin,'Content-Type':'application/json'},body:JSON.stringify({action:'connect',authMode:'key',apiKey:'fictional-key-for-testing-only',csrf})});
   assert.equal(login.status,200,await login.text());
  }
  const res=await fetch(url,{method:'POST',headers:{Origin:new URL(url).origin,'Content-Type':'application/json'},body:JSON.stringify({action:'start',fileName:'dev.xlsx',workbook,csrf,browserConfirm:module!=='studioOnly',modules:unified?(module==='studioOnly'?['departments']:['departments','screening_questions','job_specific_questions','question_sets']):mapped?['access_groups','screening_questions','job_specific_questions','question_sets']:[module],mode,tenant:browserID,apiCompany:'demo123',apiConfirm:true})});
  assert.equal(res.status,200,await res.text());
  function mock(q){if(q.write){writes++;assert(writes<=writeCount)}if(q.path.startsWith(base)||q.path.startsWith('/settings/api/required-merge-fields'))return {status:200,body:structuredClone(fixture(q.method,q.path.split('?')[0],q.body))};return s.handle(q)}
  const cx=vm.createContext({Blob,TextEncoder,TextDecoder,Response,CompressionStream,DecompressionStream,atob,btoa,crypto,setTimeout,mock});cx.window=cx;
  for(let i=1;i<=40;i++){
   const n=await wait('tick'+i,'done');
   if(n==='done')break;
   const script=read(p(n)).replace('const frame=inputFrame;', 'window.SRBrowser.guard=()=>{};window.SRBrowser.dispatch=mock;const frame=inputFrame;');
   vm.runInContext(script+'\nExecuteScript()',cx,{timeout:5000});
   for(let j=0;j<500&&cx.__srTransfer?.result.status==='WAIT';j++)await sleep(10);
   const v=cx.__srTransfer.result;assert.equal(v.status,'READY',v.message);
   let tick=v.inlineB64||cx.__SRPadOutput.value;
   if(v.codec==='gzip')tick=z.gunzipSync(Buffer.from(tick,'base64')).toString('ascii');
   send(n,tick);
   if(await wait('send'+i,'tick'+(i+1),'done')==='send'+i)send('send'+i,Buffer.from(JSON.stringify(mock(JSON.parse(read(p('send'+i)))))).toString('base64'));
  }
  assert.equal(await exit,0,errors);
  const allRows=JSON.parse(read(p('done')));
  if(unified&&mode==='Create'){
    assert.equal(allRows.length,15);
    assert(allRows.every(r=>r.status==='CREATED_VERIFIED'),JSON.stringify(allRows.map(r=>[r.module,r.status,r.code])));
    assert.equal(writes,15);assert.equal(departments.length,1);
    assert.equal(s.state.sets.length,4);assert(s.state.sets.every(x=>!x.active&&x.questions.length===2));
    console.log('PASS unified workbook, 15 verified mock creations, 4 inactive sets');
    return;
  }
  if(unified){
    assert.equal(writes,0);
    assert.equal(allRows.length,module==='studioOnly'?1:15);
    assert.equal(allRows.filter(r=>r.module==='departments'&&r.status==='PLANNED').length,1,JSON.stringify(allRows.map(r=>[r.module,r.code])));
    assert(allRows.every(r=>r.status==='PLANNED'),JSON.stringify(allRows.map(r=>[r.module,r.code])));
    console.log('PASS unified',module,allRows.length,'planned, zero saves');
    return;
  }
  const [row]=allRows;
  console.log(file,mode,row.status,row.code,writes);assert.equal(row.status,expected,JSON.stringify(row).slice(0,1000));assert.equal(writes,writeCount);
  return row.recordId;
 }finally{clearInterval(api);if(child.exitCode===null){child.kill();await exit}}
}
(async()=>{try{
 for(const m of (process.argv.length>2?process.argv.slice(2):['screening_questions','job_specific_questions','question_sets','access_groups','communication_templates'])){
 await run('Analyze','PLANNED',0,m);
 if(m==='studioMixed')await run('Create','CREATED_VERIFIED',15,m);
 if(m.startsWith('studio'))continue;
 const id=await run('Create','CREATED_VERIFIED',1,m);assert(id);
 await run('Create','EXISTING_VERIFIED',0,m);
 assert.equal(await run('Update','UPDATED_VERIFIED',1,m),id);
 await run('Update','EXISTING_VERIFIED',0,m);
 }
 if(process.argv.length===2){
  assert.equal(s.state.sets[0].active,false);
  assert.equal(s.state.sets[0].questions[0].required,true);
  assert.equal(groups.length,1);
  assert.match(JSON.stringify(groups[0]),/"v2"/);
  assert.equal(templates.length,1);
  assert.equal(templates[0].template.channelContent.EMAIL.subject,'Example 2');
  console.log('PASS 25 Windows scenarios across 5 modules, 5 verified creates, 5 same-ID updates, 0 repeat writes.');
 }
}finally{fs.rmSync(root,{recursive:true,force:true})}})().catch(e=>{console.error(e);process.exitCode=1});
