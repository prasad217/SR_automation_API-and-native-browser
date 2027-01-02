// Only authorized GETs and scoped read-only question searches may stay in one PAD cycle.
// The engine decides the next step after each receipt. Stop at any write/approval.
async function SRCollectReads(input,runTick,dispatch,transferId,host=globalThis){
 const start=Date.now(),readTimings=[];
 // Save the identities before the planner can compact the trace. Never acknowledge a write by position alone.
 const writeReceipts=(input.trace||[]).filter(x=>x.request?.write).map(x=>x.nonce);
 let step=runTick(input);
 while(step.kind==='REQUEST' && readTimings.length<12 && Date.now()-start<20000){
  const r=step.request,f=step.frame;
  const lookup=f.settings.policy?.groupLookups===true&&r.method==='LOOKUP'&&
     r.path==='/settings/api/screening-questions'&&['fresh-duplicate','verify-question-lookup'].includes(r.tag)&&
     f.phase==='EXECUTE'&&!!f.approvedFingerprint&&f.reconcile!==true&&
     ['job_specific','library'].includes(r.body?.scope)&&typeof r.body.name==='string'&&!!r.body.name.trim()&&
     Object.keys(r.body).sort().join(',')==='name,scope'&&
     f.settings.modules.includes(r.body.scope==='library'?'screening_questions':'job_specific_questions');
  if((!lookup&&(r.method!=='GET'||r.body!==null))||r.write!==false||r.transport!=='browser'||
     r.internalApproved!==true||f.settings.internalApproved!==true||r.tenantId!==f.settings.tenantId||
     JSON.stringify(r.target??null)!==JSON.stringify(f.settings.target??null)||!f.settings.modules.length||
     !f.settings.modules.every(m=>['screening_questions','question_sets','job_specific_questions','communication_templates','access_groups'].includes(m))||
     (f.settings.modules.includes('access_groups')&&!(f.settings.publicApi&&f.settings.apiAuthorized))||
     !f.settings.modules.some(m=>m!=='access_groups')||
     !/^\/(settings\/api\/(screening-questions|criteria-question-sets|communication-templates|required-merge-fields|dictionary\/currencies)|backoffice\/web\/criteria)(?:[/?]|$)/.test(r.path))break;
  const key='read-'+transferId+'-'+readTimings.length;
  let response; const before=Date.now();
  for(let i=0;i<550;i++){
   response=dispatch(r,f.runId,key);
   if(response.status!==102)break;
   if(Date.now()-before>32000)break;
   await new Promise(resolve=>setTimeout(resolve,65));
  }
  if(response.status===102)response={status:0,body:{message:'Read timed out.'}};
  else if(host.__SRRequests)delete host.__SRRequests[f.runId+':'+key+':'+r.tag];
  readTimings.push({tag:r.tag,http:response.status,ms:Date.now()-before});
  // Preserve every occurrence so a repeated ID remains ambiguous. Never filter discovery.
  if(response.status===200 && ['pre-set-question-dependencies','pre-activation-question-dependencies'].includes(r.tag)
     &&r.path==='/settings/api/screening-questions'&&Array.isArray(r.dependencyIds)&&r.dependencyIds.length){
   const ids=new Set(r.dependencyIds),select=rows=>rows.filter(q=>!q||ids.has(q.id));
   if(Array.isArray(response.body))response={...response,body:select(response.body)};
   else if(Array.isArray(response.body?.content))response={...response,body:{...response.body,content:select(response.body.content)}};
  }
  f.trace.push({request:r,response});
  step=runTick(f);
  if(response.status<200||response.status>=300)break;
 }
 if(readTimings.length)step.readTimings=readTimings;
 if(writeReceipts.length && ['OUTCOME','REQUEST'].includes(step.kind))step.writeReceipts=writeReceipts;
 // The Windows handler discards the trace immediately on these outcomes. Keep uncertain traces.
 if(step.kind==='OUTCOME' && step.outcome && !step.outcome.halt && step.outcome.status!=='WRITE_UNCONFIRMED')step.frame.trace=[];
 return step;
}
if(typeof module!=='undefined'&&module.exports)module.exports=SRCollectReads;
