const fs=require('fs'),vm=require('vm'),assert=require('assert/strict'),path=require('path'),os=require('os');
const root='SR_Universal/Runtime/v1.4.5-api4.3-fast2/';
const F=require(process.env.FIXTURE||'../../pad-universal/tests/synthetic-server.cjs');
const js=fs.readFileSync(root+'LibraryLookupEngine.js','utf8'),ctx={};
vm.runInNewContext(js.slice(js.indexOf('/* SR Universal runtime'),js.indexOf('/* Small PAD packets')),ctx);
const U=ctx.SRUniversal,dispatch=fs.readFileSync(root+'DispatchRequest.js','utf8');
function send(q,reply){
 const code=dispatch.slice(dispatch.lastIndexOf('function decode(')).split('let response=SRBrowser.dispatch')[1];
 assert(code);
 const filter=dispatch.slice(dispatch.lastIndexOf('if(response.status===200&&request.method'),dispatch.lastIndexOf('return JSON.stringify({pending:response.status'));
 return vm.runInNewContext(filter+';response',{request:q,response:reply});
}
(async()=>{
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'sets-'));
 try{
 const server=new F.SyntheticServer(dir);
 for(let i=0;i<1000;i++)server.state.questions.push(server.question({name:'Q'+i,text:'Sample '+i,type:'info',scope:'library'}));
 const book=F.workbook([F.table('Screening Question Sets',['Set Name','Question Name','Job Ad Type','Org Field: Country','Required','Active'],Array.from({length:4},(_,i)=>['Set '+i,'Q1','Public','Fixtureland '+i,'No','No']))]);
 let reads=0;
 const result=await F.drive(U,F.frame(book,{...F.settings(),modules:['question_sets']}),{request:async q=>{
 const r=server.handle(q);
 if(!q.dependencyIds)return r;
 reads++;
 const rows=Array.isArray(r.body)?r.body:r.body.content;
 assert.equal(rows.length,1000);
 const picked=send(q,r).body;
 assert.equal((picked.content||picked).length,1);
 assert.equal(send(q,{...r,body:[rows[1],rows[1]]}).body.length,2);
 assert.equal(send(q,{...r,body:[rows[0]]}).body.length,0);
 assert.equal(send({...q,tag:'question-inventory'},r),r);
 return send(q,r);
 }});
 assert.equal(reads,4);
 assert.equal(result.outcomes.length,4);
 for(const o of result.outcomes)assert.equal(o.status,'CREATED_VERIFIED');
 assert.equal(server.log.filter(x=>x.tag==='fresh-duplicate').length,0);
 assert.equal(server.log.filter(x=>x.tag==='fresh-set-constraints').length,4);
 console.log(result.requests,'requests, four verified inactive sets, four targeted transfers');
 }finally{fs.rmSync(dir,{recursive:true,force:true})}
})();
