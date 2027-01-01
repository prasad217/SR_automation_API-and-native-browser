const F=require('./synthetic-server.cjs'),vm=require('vm'),fs=require('fs'),assert=require('node:assert/strict'),env={structuredClone};
const js=fs.readFileSync(__dirname+'/../runtime/LibraryLookupEngine.js','utf8');
vm.runInNewContext(js.slice(js.indexOf('/* SR Universal runtime'),js.indexOf('window.__SRBuild=')),env);
const B=env.SRBridge;
const modules=['screening_questions','question_sets','job_specific_questions','communication_templates'];
const workbook=JSON.parse(fs.readFileSync(0,'utf8').replace(/^\uFEFF/,''));
let f=F.frame(workbook,{...F.settings(),modules,mode:'Analyze',localPreflight:true,requireCompleteSets:true,interactiveResolution:true}),s=new F.SyntheticServer(fs.mkdtempSync(require('path').join(require('os').tmpdir(),'sr-sample-')));
const orig=s.field.bind(s);s.field=()=>{let v=orig();v.values[0].label='New Zealand';v.values[1].label='Australia';return v};
const comm={'/settings/api/communication-templates/types':['NORMAL_MESSAGE'],'/settings/api/communication-templates':[],'/settings/api/required-merge-fields':{NORMAL_MESSAGE:[]},'/settings/api/communication-templates/languages':[{locale:'en',templateCount:1}]};
let planned=false;
for(let i=0;i<40;i++){
 const t=B.tick(structuredClone(f));f=structuredClone(t.frame);
 if(t.kind==='REQUEST'){
  assert(!t.request.write && ['GET','LOOKUP'].includes(t.request.method));
  const val=comm[t.request.path.split('?')[0]];
  f.trace.push({request:t.request,response:val?{status:200,body:val}:s.handle(t.request)});
 }else{
  assert.equal(t.kind,'APPROVAL',JSON.stringify(t.error));
  const ops=f.plan?.ops||[];
  console.log(f.phase,ops.map(o=>[o.module,o.status,o.code]),f.plan?.issues?.map(o=>o.code));
  assert.equal(ops.length,8);assert(ops.every(o=>o.status==='READY'));planned=true;break;
 }
}
assert(planned);
