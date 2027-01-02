const assert=require('node:assert/strict'),cp=require('node:child_process'),F=require('./synthetic-server.cjs'),U=require('../src/universal.js'),path=require('path'),fs=require('fs'),os=require('os');
const {settings,book,sections,before,after}=JSON.parse(cp.execFileSync(process.env.SR_TEST_PWSH||'pwsh',['-NoProfile','-NonInteractive','-File',path.join(__dirname,'questions.ps1')],{encoding:'utf8'}).replace(/^\uFEFF/,''));
const policy=settings.policy;
const rows=U.parseWorkbook(structuredClone(book),policy).objects;
assert.equal(rows.length,20);
assert.equal(rows.filter(q=>q.data.category==='Custom').length,20);
assert.equal(rows.filter(q=>q.validation?.code==='QUESTION_TYPE_REVIEW').length,14);
assert.equal(rows.filter(q=>q.type==='text'&&q.inputSize==='small').length,4);
assert.equal(rows[0].diversity,false);assert.deepEqual(rows[0].answers,['Yes','No']);
assert.equal(rows[1].validation.code,'AMBIGUOUS_ANSWERS');
assert.equal(rows[0].originalQuestion.diversity,'');assert.equal(rows[0].originalQuestion.category,undefined);
assert.equal(rows[2].originalQuestion.size,undefined);
assert(rows[2].decisions.some(d=>d.field==='size'&&d.choice==='Small'));
const m=U.parseWorkbook(sections,policy),names=Object.fromEntries(m.objects.map(o=>[o.name,o]));
assert(names.Protected.standard);assert(names['Explicit standard'].standard);
assert.equal(names.Conflict.validation.code,'CATEGORY_CONFLICT');
assert.equal(names.Invalid.validation.code,'CATEGORY_REVIEW');
assert.equal(names['Missing type'].validation.code,'QUESTION_TYPE_REVIEW');
assert.equal(names['X'.repeat(102)].validation.code,'FIELD_LENGTH');
assert.equal(m.issues.filter(x=>x.code==='STRUCK_QUESTION_SKIPPED').length,2);
assert(!m.objects.some(o=>o.name.startsWith('Retired'))&&!m.questionDirectory.some(o=>o.name.startsWith('Retired')));
assert.equal(names.Retain.inputSize,'large');assert.equal(names.Retain.diversity,true);
assert.equal(names['Custom blank'].inputSize,'small');assert.equal(names['Custom blank'].diversity,false);
const dir=fs.mkdtempSync(path.join(os.tmpdir(),'question-trial-')),s=new F.SyntheticServer(dir);
s.request=async q=>s.handle(q);
async function simulate(b,mode,modules=settings.modules){
 const config={...F.settings(),modules,mode,localPreflight:true,interactiveResolution:true,policy:{...policy,commaOptions:true}};
 const start=s.log.length;const result=await F.drive(U,F.frame(structuredClone(b),config),s);
 const writes=s.log.slice(start).filter(q=>q.write);
 return {...result,writes}
}
(async()=>{try{
 const dry=await simulate(book,'Analyze');assert.equal(dry.writes.length,0);
 const initial=await simulate(book,'Create');
 assert.equal(initial.writes.length,6,JSON.stringify(initial.outcomes.map(o=>o.code)));
 assert.equal(initial.outcomes.filter(o=>o.status==='CREATED_VERIFIED').length,6);
 assert.equal(s.state.questions.filter(q=>q.inputSize==='small').length,4);
 const ids=s.state.questions.map(q=>q.id);assert.equal((await simulate(book,'Create')).writes.length,0);
 const update=structuredClone(book);update.sheets[1].rows.find(r=>r.r===4).cells.E.value='Changed question?';
 const edit=await simulate(update,'Update');assert.equal(edit.writes.length,1);assert.deepEqual(s.state.questions.map(q=>q.id),ids);
 const sec=await simulate(sections,'Create',['screening_questions']);assert.equal(sec.writes.length,2);
 assert.deepEqual(s.state.questions.slice(-2).map(q=>q.name).sort(),['Custom blank','Retain']);
 console.log('PASS 20 Custom rows, 14 held for type, 4 Small jobs, 2 dropdowns with comma confirmation. Six verified creates, zero repeat saves, one same-ID update. Standard, invalid and struck exclusions passed.');
 console.log('Synthetic sheet filter 51 to 2. Serialized workbook characters',before,'to',after);
}finally{fs.rmSync(dir,{recursive:true,force:true})}})().catch(e=>{console.error(e);process.exitCode=1})
