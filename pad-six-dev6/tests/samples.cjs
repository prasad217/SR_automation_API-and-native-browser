const F=require('./synthetic-server.cjs'),{fake}=require('./six-fixture.cjs'),fs=require('fs'),a=require('node:assert/strict');
const code=fs.readFileSync('runtime/LibraryLookupEngine.js','utf8');
const U=new Function('module','exports',code.slice(code.indexOf('/* SR Universal'),code.indexOf('/* Small PAD'))+'\nreturn module.exports;')({exports:{}},{});
const books=JSON.parse(fs.readFileSync(0,'utf8'));
(async()=>{
 const s=fake(0);s.request=async q=>s.handle(q);
 try{
  for(const [i,mode,expected] of [[1,'Update','REVIEW_REQUIRED'],[0,'Create','CREATED_VERIFIED'],[0,'Create','EXISTING_VERIFIED'],[1,'Update','UPDATED_VERIFIED'],[1,'Update','EXISTING_VERIFIED']]){
   let [name,headers,row]=books[i];
   const frame=F.frame(F.workbook([F.table(name,headers,[row],1)]),{...F.settings(),mode,modules:['screening_questions'],localPreflight:true,requireCompleteSets:true,interactiveResolution:true});
   const result=await F.drive(U,frame,s);
   a.equal(result.outcomes.length,1);a.equal(result.outcomes[0].status,expected);console.log(mode,expected)
  }
  a.equal(s.state.questions.length,1);a.equal(s.state.questions[0].label,books[1][2][1]);
  const writes=s.log.filter(q=>q.write);a.equal(writes.length,2);a.equal(writes[1].body.existingId,s.state.questions[0].id);
 }finally{s.clean()}
})().catch(e=>{console.error(e);process.exitCode=1});
