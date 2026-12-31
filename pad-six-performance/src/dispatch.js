const packet=decode('__SR_FRAME_PACKET__'),first=decode('__SR_REQUEST_PACKET__');
if(first.transport==='public')throw Error('Public requests must be dispatched in the Windows runtime.');
const nonce=packet.trace[0].nonce, key=(packet.objectKey||'discovery')+':'+nonce;
function eligible(q){
 if(!q||q.method!=='GET'||q.body!==null||q.write!==false||q.transport!=='browser'||q.internalApproved!==true||
    q.tenantId!==first.tenantId||JSON.stringify(q.target)!==JSON.stringify(first.target))return false;
 const path=q.path;
 if(/^(question-inventory|pre-set-question-dependencies)$/.test(q.tag))return path==='/settings/api/screening-questions';
 if(/^(set-inventory|fresh-set-constraints)$/.test(q.tag))return path==='/settings/api/criteria-question-sets';
 if(/^(organization-fields|fresh-organization-fields)$/.test(q.tag))return path==='/backoffice/web/criteria/fields?includeInactive=true&useLegacyCriteriaKeys=true&providePermittedInfo=false';
 return /^org-values:[A-Za-z0-9_-]+:0$/.test(q.tag)&&path==='/backoffice/web/criteria/'+q.tag.split(':')[1]+'/values?applyCriteriaAvailability=false';
}
function selectRows(request,response){
/*FILTER*/
 return response;
}
let state=window.__padReadGroup;
if(!state||state.nonce!==nonce||state.runId!==packet.runId){
 let next=null;
 if(eligible(first)&&window.__SRBuild==='BUILD_ID'&&window.SRBridge?.preview){
  try{next=window.SRBridge.preview(packet)}catch(_){next=null}
 }
 state=window.__padReadGroup={nonce,runId:packet.runId,next,request:first,started:performance.now(),rows:[],clocks:[]};
 state.since=state.started;
}
if(state.done)return state.done;
for(;;){
 const q=state.rows.length?state.request:first,slot=state.rows.length?key+':'+state.rows.length:key;
 if(state.rows.length&&(!eligible(first)||!eligible(q)||state.rows.length>=4))throw Error('Unexpected read group');
 const result=SRBrowser.dispatch(q,packet.runId,slot);
 if(result.status===102)return '{"pending":true}';
 const now=performance.now(),response=selectRows(q,result);
 state.clocks.push(Math.max(0,Math.round(now-state.since)));
 state.rows.push({request:q,response});
 // Only the filtered response is retained for replay. A completed poll
 // reuses the serialized result instead of issuing the same request again.
 if(window.__SRRequests)delete window.__SRRequests[packet.runId+':'+slot+':'+q.tag];
 let next=null;
 if(state.next&&state.rows.length<4&&response.status===200&&now-state.started<8000){
  try{next=state.next(q,response)}catch(_){next=null}
 }
 if(eligible(next)&&!state.rows.some(r=>r.request.tag===next.tag)){
  state.request=next;state.since=performance.now();continue;
 }
 const value={...state.rows[0].response,padReceipt:{nonce,ms:state.clocks,extra:state.rows.slice(1)}};
 state.done=JSON.stringify({pending:false,responseB64:encode(value)});
 state.rows=[];state.request=null;state.next=null;
 return state.done;
}
