'use strict';
const {JSDOM}=require('jsdom'),assert=require('node:assert/strict'),fs=require('node:fs'),os=require('node:os'),path=require('node:path'),{spawn}=require('node:child_process');
const root=fs.mkdtempSync(path.join(os.tmpdir(),'properties-selector-')),p=f=>path.join(root,f);
const child=spawn(process.env.SR_TEST_PWSH||'powershell.exe',['-NoProfile','-NonInteractive','-File',path.join(__dirname,'roundtrip.ps1'),root,p('ready'),'-SelectorOnly']);
let diagnostics='',seq=0,writes=0,dom;
child.stderr.on('data',b=>diagnostics+=b);child.stdout.on('data',b=>diagnostics+=b);
const exit=new Promise(r=>child.once('exit',r));
const base='/configuration/candidate-properties',parent={id:'f1',key:'colour',label:'Colour',type:'SINGLE_SELECT'},items=[];
function reply({method,path,body}){
 if(method==='GET'){
  if(path==='/configuration/company')return {identifier:'demo123',name:'Mock'};
  if(path===base)return {totalFound:1,content:[parent]};
  if(path===base+'/f1')return parent;
  if(path==='/configuration/v2/candidate-properties/f1/values')return {content:items,nextPageId:null};
  if(path===base+'/f1/values/v1')return items[0];
  if(path==='/configuration/offer-properties')return {categories:[{id:'salary',properties:[{key:'base',label:'Base pay',type:'NUMBER',required:true}]}]};
 }
 assert.equal(method,writes?'PUT':'POST');assert.equal(path,base+'/f1/values'+(writes?'/v1':''));
 const label=writes?'Amber':'Red';assert.deepEqual(JSON.parse(body),{label});writes++;
 return items[0]={id:'v1',label};
}
const bridge=setInterval(()=>{
 const key='api'+(seq+1);
 if(!fs.existsSync(p(key)))return;
 try{seq++;fs.writeFileSync(p('temp'),JSON.stringify(reply(JSON.parse(fs.readFileSync(p(key),'utf8')))));fs.renameSync(p('temp'),p(key+'.reply'))}
 catch(err){diagnostics+=err.stack;child.kill()}
},10);
(async()=>{try{
 for(let i=0;i<800&&!fs.existsSync(p('ready'));i++)await new Promise(r=>setTimeout(r,25));
 const url=fs.readFileSync(p('ready'),'utf8');assert.equal(new URL(url).hostname,'127.0.0.1');
 dom=new JSDOM(await(await fetch(url)).text(),{url,runScripts:'dangerously',beforeParse(w){
  w.fetch=(u,o)=>{assert.equal(u,new URL(url).pathname);return fetch(url,{...o,headers:{...o.headers,Origin:new URL(url).origin}})};
 }});
 const d=dom.window.document,$=id=>d.getElementById(id);
 $('showInventory').click();assert($('inventoryPanel').open&&$('editor').open);
 $('auth').value='key';$('apiKey').value='only-an-offline-fixture';
 await $('connect').onclick();assert.equal($('inspect').disabled,false,$('company').textContent);
 for(const [kind,expected] of [['applications','SINGLE_SELECT'],['offers','salary/base']]){
  $('kind').value=kind;$('kind').onchange();await $('inspect').onclick();assert($('records').textContent.includes(expected),$('count').textContent);
 }
 $('kind').value='applicationValues';$('kind').onchange();$('parentField').value='f1';
 for(const [mode,label] of [['Create','Red'],['Update','Amber']]){
  d.querySelector('input[value="'+mode+'"]').click();
  $('ref').value=writes?'v1':'';$('newLabel').value=label;
  await $('previewConfig').onclick();assert.match($('review').textContent,/READY/);
  assert($('approveConfig').disabled);
  $('confirmCompany').value='wrong';$('confirmCompany').oninput();assert($('approveConfig').disabled);
  $('confirmCompany').value='demo123';$('confirmCompany').oninput();assert(!$('approveConfig').disabled);
  await $('approveConfig').onclick();assert.match($('review').textContent,/VERIFIED/);
  await $('inspect').onclick();assert($('records').textContent.includes(label));
  await $('previewConfig').onclick();assert.match($('review').textContent,/EXISTING/);assert($('approveConfig').disabled);
 }
 $('newLabel').value='RejectSample';
 await $('previewConfig').onclick();assert.match($('review').textContent,/READY/);
 $('confirmCompany').value='demo123';$('confirmCompany').oninput();
 await $('approveConfig').onclick();assert.match($('review').textContent,/HOLD_VALIDATION/);
 await $('reconcileConfig').onclick();assert.match($('review').textContent,/REJECTED_UNCHANGED/);
 assert(!$('closeRejected').hidden);assert($('closeRejected').disabled);
 $('confirmCompany').value='demo123';$('confirmCompany').oninput();assert(!$('closeRejected').disabled);
 await $('closeRejected').onclick();assert.match($('review').textContent,/CLOSED_NO_CHANGE/);
 $('newLabel').value='Fresh';await $('previewConfig').onclick();assert.match($('review').textContent,/READY/);
 assert.equal(writes,2);await $('cancel').onclick();assert.equal(await exit,0,diagnostics);
 console.log('PASS localhost API selector, field and offer inventory, company approval, create, rename, readback and repeat suppression.');
}finally{
 clearInterval(bridge);dom?.window.close();if(child.exitCode===null){child.kill();await exit}
 fs.rmSync(root,{recursive:true,force:true});
}})().catch(e=>{console.error(e,diagnostics);process.exitCode=1});
