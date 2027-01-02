const {JSDOM}=require('jsdom'),fs=require('fs'),assert=require('node:assert/strict');
const html=fs.readFileSync('runtime/operation-selector.html','utf8');
const extra=['departments','fields','values','applications','applicationValues','processes','offers'];
(async()=>{
let count=0;
for(const op of ['Analyze','Create','Update'])for(const mods of [...extra.map(x=>[x]),extra,[...extra,'access_groups','job_specific_questions','screening_questions','question_sets','communication_templates']]){
 const mixed=mods.includes('screening_questions'),calls=[];
 const dom=new JSDOM(html,{url:'http://127.0.0.1:5755/run/test',runScripts:'dangerously',beforeParse(w){w.fetch=async(url,o)=>{calls.push(JSON.parse(o.body));return {ok:true,json:async()=>({ok:true,company:{name:'Test',id:'testco'}})}}}});
 const w=dom.window,d=w.document,el=id=>d.getElementById(id);
 try{
 Object.defineProperty(el('workbook'),'files',{value:[new w.File(['fixture'],'One.xlsx')]});
 d.querySelector('input[value="'+op+'"]').click();
 for(const m of mods)d.querySelector('#modules input[value="'+m+'"]').click();
 assert.equal(el('apiSheet').hidden,false);
 assert.equal(el('apiPanel').hidden,false);
 assert.equal(el('browserPanel').hidden,!mixed);
 assert.equal(el('start').disabled,true);
 if(op!=='Analyze'&&mods.some(k=>['applications','processes','offers'].includes(k)||k==='departments'&&op==='Update'))assert.match(el('routing').textContent,/unavailable/);
 await el('connect').onclick();el('apiConfirm').click();
 if(mixed){assert.equal(el('start').disabled,true);el('tenant').value='testco';el('browserConfirm').click()}
 assert.equal(el('start').disabled,false);
 await el('start').onclick();
 assert.equal(calls.filter(x=>x.workbook).length,1);
 const data=calls.at(-1);assert.equal(data.action,'start');assert.equal(data.mode,op);
 assert.deepEqual([...data.modules].sort(),[...mods].sort());
 assert.equal(data.fileName,'One.xlsx');assert.equal(data.apiCompany,'testco');
 assert.equal(data.browserConfirm,mixed);count++;
 }finally{dom.window.close()}
}
console.log('PASS',count,'selector scenarios for routing, capabilities and single upload')
})().catch(e=>{console.error(e);process.exitCode=1})
