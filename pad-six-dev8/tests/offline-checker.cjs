const fs=require('fs'),assert=require('node:assert/strict'),{JSDOM}=require('jsdom');
const dom=new JSDOM(fs.readFileSync(require("node:path").join(__dirname,"../DEV8_Question_Check.html"),'utf8'),{runScripts:'dangerously',beforeParse(w){ Object.assign(w,{Blob,TextDecoder,DecompressionStream}); }});
const w=dom.window, $=id=>w.document.getElementById(id);
(async()=>{for(let i of ['question-layout','question-sections']){
const input=fs.readFileSync(__dirname+"/data/"+i+'.xlsx');
const file={name:'test.xlsx',arrayBuffer:async()=>input.buffer.slice(input.byteOffset,input.byteOffset+input.byteLength),size:input.length};
$('commas').checked=false;await $('file').onchange({target:{files:[file]}});
const summaries=()=>Array.from(w.document.querySelectorAll('section p')).map(n=>n.textContent);
console.log(i,$('msg').textContent,summaries());
if(i==='question-layout'){
 assert.match(summaries()[0],/2 rows · 1 need review/);assert.match(summaries()[1],/18 rows · 14 need review/);
 $('commas').checked=true;await $('commas').onchange();assert.match(summaries()[0],/2 rows · 0 need review/);
 $('only').click();assert.match($('results').textContent,/size → Small/);$('only').click()
}else{
 assert.match(summaries()[0],/2 standard rows skipped/);assert.equal(summaries().filter(t=>t.includes('crossed-out')).length,2);
 console.log($('results').textContent.slice(-480))
}
}})().catch(e=>{console.error(e);process.exitCode=1})
