const {JSDOM}=require('jsdom'),fs=require('fs'),assert=require('node:assert/strict');
const html=fs.readFileSync('runtime/operation-selector.html','utf8');
(async()=>{
const main=fs.readFileSync('pages/Main.txt','utf8');
const target='http://127.0.0.1:5755/run/0123456789abcdef0123456789abcdef';
const probe=main.match(/SET PlannerProbe TO \$'''(.+?)'''/)[1].replaceAll('\\"','"').replace('%PlannerURL%',target);
for(const url of [target,target+'2',target+'#other','https://www.smartrecruiters.com/']){
 const dom=new JSDOM(html,{url});
 const check=Function('location','document',probe+';return ExecuteScript()');
 assert.equal(check(dom.window.location,dom.window.document),url===target?'READY':'WRONG_TAB');
 assert.equal(check(dom.window.location,{getElementById:()=>null}),'WRONG_TAB');
 dom.window.close();
}
console.log('PASS unique Chrome selector probe and wrong-tab cases');
for(const op of ['Analyze','Create','Update'])for(const mods of [['screening_questions','question_sets'],['job_specific_questions'],['access_groups'],['question_sets','access_groups'],['communication_templates']]){
 const calls=[];
 const dom=new JSDOM(html,{url:'http://127.0.0.1:5755/run/test',runScripts:'dangerously',beforeParse(w){w.fetch=async(url,o)=>{let data=JSON.parse(o.body);calls.push(data);return {ok:true,json:async()=>({ok:true,company:{name:'Test',id:'testco'}})}}}});
 const w=dom.window,d=w.document,el=id=>d.getElementById(id);
 Object.defineProperty(el('workbook'),'files',{value:[new w.File(['mock file'],'Demo.xlsx')]});
 for(const m of mods)d.querySelector('input[value="'+m+'"]').click();
 if(mods.includes('access_groups')){await el('connect').onclick();el('apiConfirm').click()}
 if(mods.some(m=>m!=='access_groups')){el('tenant').value='testco';el('browserConfirm').click()}
 assert.equal(d.querySelectorAll('#modules input:enabled').length,12);
 assert.equal(d.querySelectorAll('input[name=mode]:enabled').length,3);
 assert.equal(el('start').disabled,false);
 if(op!=='Analyze'){
  d.querySelector('input[value="'+op+'"]').click();
  assert.equal(el('start').disabled,true);
  if(mods.includes('access_groups'))el('apiConfirm').click();
  if(mods.some(m=>m!=='access_groups'))el('browserConfirm').click();
 }
 if(mods.includes('communication_templates')&&op==='Update'){
  assert.equal(el('start').disabled,true);
  await el('start').onclick();assert.equal(calls.length,0);await el('connect').onclick();el('apiConfirm').click();assert.equal(el('start').disabled,false);
 }
 assert.equal(el('start').disabled,false);
 if(mods.length===2&&mods.includes('access_groups'))assert.match(el('summary').textContent,/Public API . Browser/);
 const selectedQuestions=mods.some(m=>m.includes('question'));
 assert.equal(el('qPanel').hidden,!selectedQuestions);
 if(selectedQuestions){
  assert.equal(el('qSize').value,'Small');assert.equal(el('qDiversity').value,'no');
  assert.equal(el('qComma').checked,false);assert.equal(el('qFast').checked,false);
  if(!mods.includes('access_groups')){el('qFast').click();el('qComma').click()}
 }
 await el('start').onclick();
 let data=calls.at(-1);
 if(selectedQuestions){assert.equal(data.qDiversity,true);assert.equal(data.qSize,'Small');assert.equal(data.qComma,!mods.includes('access_groups'));assert.equal(data.qFast,!mods.includes('access_groups'))}
 else assert.equal(data.qSize,undefined);
 console.log(data.modules,data.mode,calls.map(x=>x.action),el('summary').textContent);
 assert.deepEqual(data.modules,mods.slice().sort((a,b)=>a==='access_groups'?-1:b==='access_groups'?1:0));assert.equal(data.mode,op);assert.equal(data.action,'start');dom.window.close()
}
})().catch(e=>{console.error(e);process.exitCode=1})
