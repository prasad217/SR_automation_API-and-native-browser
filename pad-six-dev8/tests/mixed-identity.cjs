const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),os=require('node:os'),{spawn}=require('node:child_process'),{JSDOM}=require('jsdom');
const wait=ms=>new Promise(r=>setTimeout(r,ms));
(async()=>{
 const root=fs.mkdtempSync(path.join(os.tmpdir(),'sr-mixed-')),p=x=>path.join(root,x),read=x=>fs.readFileSync(x,'utf8').replace(/^\uFEFF/,'');
 const ps=spawn(process.env.SR_TEST_PWSH||'powershell.exe',['-NoProfile','-NonInteractive','-File',path.join(__dirname,'mixed-identity.ps1'),root],{windowsHide:true});
 let log='',preview,monitor;
 for(const s of [ps.stdout,ps.stderr])s.on('data',b=>log+=b);
 const exit=new Promise(resolve=>ps.on('exit',resolve));
 async function until(fn){for(let i=0;i<500;i++){let val;try{val=fn()}catch(e){if(e.code!=='EBUSY')throw e;}if(val)return val;if(ps.exitCode!=null)break;await wait(40)}throw Error(log||'timeout')}
 const fetchLocal=(url,init={})=>{assert.equal(new URL(url).hostname,'127.0.0.1');return fetch(url,{...init,headers:{...init.headers,Origin:new URL(url).origin}})};
 const config=url=>({url,runScripts:'dangerously',beforeParse(w){w.TextDecoder=TextDecoder;w.fetch=(u,i)=>fetchLocal(new URL(u,url),i)}});
 try{
  const url=await until(()=>fs.existsSync(p('url'))&&read(p('url')));
  preview=new JSDOM(await(await fetchLocal(url)).text(),config(url));
  const win=preview.window,d=win.document,e=x=>d.getElementById(x);
  const file=new win.File([fs.readFileSync(path.join(__dirname,'../samples/Unified_DEV8.xlsx'))],'Test.xlsx');
  Object.defineProperty(e('workbook'),'files',{value:[file]});
  d.querySelector('input[value="Create"]').click();
  for(const m of ['screening_questions','question_sets','job_specific_questions','access_groups'])d.querySelector('#modules input[value="'+m+'"]').click();
  e('auth').value='key';e('auth').onchange();e('apiKey').value='fictional-key-for-testing-only';await e('connect').onclick();
  assert.match(e('company').textContent,/Company verified/);e('apiConfirm').click();
  const id='0123456789abcdef01234567';
  e('tenant').value='f'.repeat(24);e('browserConfirm').click();
  for(const [probe,msg] of [['ok',/another browser tenant/],['denied',/HTTP 403/],['missing',/verifiable/]]){
   fs.writeFileSync(p('probe'),probe);await e('start').onclick();assert.match(e('status').textContent,msg);assert(!fs.existsSync(p('live')));
  }
  e('tenant').value=id;e('tenant').dispatchEvent(new win.Event('input'));e('browserConfirm').click();
  fs.writeFileSync(p('probe'),'ok');await e('start').onclick();
  assert.match(e('status').textContent,/Run tab/);
  const live=await until(()=>fs.existsSync(p('live'))&&read(p('live'))),state=path.join(path.dirname(live),'run-state.js');
  monitor=new JSDOM(read(live),config('file:///run.html'));
  const m=monitor.window,el=x=>m.document.getElementById(x);
  let old='';
  for(const answer of ['choices','no','yes']){
   const u=await until(()=>{m.eval(read(state));return !el('act').hidden&&el('act').href!==old&&el('act').href});
   old=u;assert.match(m.document.title,/Action needed/);
   const body=await(await fetchLocal(u)).text();
   const post=x=>fetchLocal(u,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(x)});
   if(answer==='choices'){
    assert.match(body,/Resolve workbook references/);
    assert.equal((await post({choices:[]})).status,200);continue;
   }
   assert.equal((await post({approve:true,token:'wrong'})).status,400);
   const form=new JSDOM(body,config(u)),get=x=>form.window.document.getElementById(x);
   assert(get('yes').disabled);assert.equal(get('rows').children.length,1);
   if(answer==='yes')get('confirm').click();
   get(answer).click();
   await until(()=>get('status').textContent.includes('Decision received'));form.window.close();
  }
  assert.equal(await exit,0,log);m.eval(read(state));assert.match(m.document.title,/Finished/);assert(el('act').hidden);console.log(log.trim());
 }finally{preview?.window.close();monitor?.window.close();if(ps.exitCode===null)ps.kill();await exit;fs.rmSync(root,{force:true,recursive:true,maxRetries:5})}
})().catch(e=>{console.error(e);process.exitCode=1});
