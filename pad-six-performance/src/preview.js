// A disposable clone drives read-ahead only. The next ordinary tick independently
// replays every request against its nonce-bound receipt before it can authorize a save.
function preview(packet){
 const original=cache.get(packet.runId);
 if(!original||!original.settings.modules.includes('question_sets')||
    original.reconcile||String(original.workerId||'')!==String(packet.workerId||'')||
    original.phase!==packet.phase||original.cursor!==packet.cursor||
    original.trace.length!==packet.prior||original.trace.some(x=>x.request.write)||
    typeof structuredClone!=='function')return null;
 const copy=structuredClone(original);
 return (request,response)=>{
   copy.trace.push({request,response});
   const next=root.SRUniversal.tick(copy);
   return next.kind==='REQUEST'?next.request:null;
 };
}
