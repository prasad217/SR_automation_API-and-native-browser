param([string]$padRunFolder,[string]$padEngineCycle)
$ErrorActionPreference='Stop'
try{
$dir=$padRunFolder
$dir=[IO.Path]::GetFullPath($dir)
if(!(Test-Path -LiteralPath $dir -PathType Container)){throw 'Run directory missing.'}
$runtime=Join-Path $env:LOCALAPPDATA 'SR_Universal\Runtime\v1.5.1-dev8.2'
function Get-SRVerifiedFile([string]$Name,[string]$Expected){
 $p=Join-Path $runtime $Name
 if(!(Test-Path -LiteralPath $p -PathType Leaf)){throw ('Missing runtime file: '+$Name)}
 if((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant() -ne $Expected){throw ('Runtime SHA-256 differs: '+$Name)}
 return $p
}
. (Get-SRVerifiedFile 'windows.ps1' 'bf0b91afe0a52cfc348b56f2a576d7c5e3ce3ffc58b3f9b803112c9dd2a75813')
function Read-Checkpoint {
 $p=Join-Path $dir 'checkpoint.json'
 $f=Read-SRHead $p
 if($f.version -ne '1.5.1-dev8.2' -or !$f.runId -or [IO.Path]::GetFullPath([string]$f.runDir) -ine $dir){throw 'Run checkpoint identity differs.'}
 return $f
}
function Set-Progress([string]$Stage,[string]$Detail){
 Set-SRRunStatus $dir $Stage $Detail
 Write-SRAtomic (Join-Path $dir 'progress.json') (ConvertTo-Json -InputObject @{stage=$Stage;detail=$Detail;updatedAt=[DateTime]::UtcNow.ToString('o')} -Compress)
}
function PacketPath([string]$Id,[string]$Kind){
 if($Id -cnotmatch '^[a-f0-9]{32}$' -or $Kind -notin @('frame','tick','response')){throw 'Invalid transfer identifier.'}
 return (Join-Path $dir ('transport-'+$Kind+'-'+$Id+'.b64'))
}

$clock=[Diagnostics.Stopwatch]::StartNew()
$f=Read-Checkpoint
if($f.deferredWorkbook){
 Set-Progress 'READ_WORKBOOK' 'Browser and requested API checks passed'
 Complete-SRWorkbookPreflight $f
 $f=Read-Checkpoint
}
$flag=Join-Path $dir 'transport-context-required.flag'
$hydrate=([int]$padEngineCycle -eq 1) -or (Test-Path -LiteralPath $flag -PathType Leaf)
Set-Progress 'PREPARE_FRAME' ('cycle '+[string]$padEngineCycle+'; phase '+$f.phase)
$mem=[IO.MemoryStream]::new()
$gz=[IO.Compression.GZipStream]::new($mem,[IO.Compression.CompressionMode]::Compress,$true)
try{
 $raw=$hydrate -and $f.phase -eq 'DISCOVER'
 if($hydrate -and !$raw){$f=Expand-SRContext $f}
 $prefix=[Text.Encoding]::UTF8.GetBytes(('['+(ConvertTo-Json -InputObject $f -Depth 100 -Compress)))
 $gz.Write($prefix,0,$prefix.Length)
 if($raw){
  $ctx=[IO.File]::OpenRead($f.contextFile)
  try{
   $actual=(Get-FileHash -InputStream $ctx -Algorithm SHA256).Hash
   if($actual -ne $f.contextHash){throw 'Immutable workbook hash differs.'}
   $ctx.Position=0
   $gz.WriteByte(44)
   $ctx.CopyTo($gz)
  }finally{$ctx.Dispose()}
 }
 $gz.WriteByte(93)
}finally{$gz.Dispose()}
$packet=[Convert]::ToBase64String($mem.ToArray());$mem.Dispose()
$id=[Guid]::NewGuid().ToString('N')
$source=''
if($hydrate){
$source=[IO.File]::ReadAllText((Get-SRVerifiedFile 'LibraryLookupEngine.js' 'f8d32e2177c7e46ebc0bcd61789f91182ecc1835d57c1798563b8489928ad695'),[Text.Encoding]::UTF8)
$marker="const frame=decode('__SR_FRAME_PACKET__');"
if(!$source.Contains($marker)){throw 'Library adapter marker differs.'}
}
$last=-1;$hash='';$inline=''
if($packet.Length -le 65536){$inline=$packet}
else{
 [IO.File]::WriteAllText((PacketPath $id 'frame'),$packet,[Text.Encoding]::ASCII)
 $hash=(Get-FileHash -LiteralPath (PacketPath $id 'frame') -Algorithm SHA256).Hash
 $last=[int][Math]::Ceiling($packet.Length/65536.0)-1
}
if($hydrate){$source=$source.Replace($marker,'const frame=inputFrame;').Replace('function ExecuteScript() {','function __SRPadTick(inputFrame) {')}
$meta=@'
function __SRPadMeta(value,id){if(typeof value!=='string'||value.length<1||value.length>536870912||!/^[A-Za-z0-9+/]+={0,2}$/.test(value))throw Error('Invalid or oversized automation packet.');if(value.length<=12000){delete window.__SRPadOutput;return {id,length:value.length,lastIndex:-1,inlineB64:value};}window.__SRPadOutput={id,value};return {id,length:value.length,lastIndex:Math.ceil(value.length/12000)-1,inlineB64:''};}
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

function startTransfer(id,parts,length,data){
 const state=window.__srTransfer={id,result:{status:'WAIT'}};
 (async()=>{
  if(parts){
   const p=window.__SRPadFrame;
   if(!p||p.id!==id||p.parts.length!==parts||p.length!==length)throw Error('Incomplete frame upload');
   data=p.parts;
   delete window.__SRPadFrame;
  }else data=[data];
  const bytes=data.map(s=>{const b=atob(s),v=new Uint8Array(b.length);for(let i=0;i<b.length;i++)v[i]=b.charCodeAt(i);return v});
  const input=new Blob(bytes).stream().pipeThrough(new DecompressionStream('gzip'));
  const [frame,context]=JSON.parse(await new Response(input).text());
  if(context){
   if(context.runId!==frame.runId)throw Error('Workbook run identity differs');
   Object.assign(context,frame);delete context.bridge;
  }
  const target=JSON.stringify([frame.runId,frame.settings.tenantId,frame.settings.target,frame.settings.modules]);
  const cold=typeof __SRPadTick==='function';
  const warm=window.__sr51;
  const clock=Date.now();
  const invoke=cold?__SRPadTick:(warm&&warm.key===target&&warm.build==='6f906a7d31cc00c056c6c5a2aaac3e43dd487cfc317b8ebcbc90bba2442afc2d'&&window.__SRBuild===warm.build&&warm.engine===window.SRUniversal&&warm.bridge===window.SRBridge?warm.invoke:null);
  const step=invoke?await SRCollectReads(context||frame,invoke,(...a)=>window.SRBrowser.dispatch(...a),id):{kind:'NEED_CONTEXT',frame};
  if(cold && !['ERROR','NEED_CONTEXT'].includes(step.kind))window.__sr51={key:target,build:'6f906a7d31cc00c056c6c5a2aaac3e43dd487cfc317b8ebcbc90bba2442afc2d',engine:window.SRUniversal,bridge:window.SRBridge,invoke};
  if(step.kind==='COMPLETE'||step.kind==='ERROR')delete window.__sr51;
  step.browserMs=Date.now()-clock;
  const f=step.frame;
  if(['REQUEST','OUTCOME'].includes(step.kind)&&f?.bridge&&f.trace?.length&&f.trace.every(x=>x.response&&/^[a-f0-9]{32}$/.test(x.nonce))){
   f.receipts=f.trace.map(x=>x.nonce);f.trace=[];
  }
  const bytesOut=new TextEncoder().encode(JSON.stringify(step)),encoded=[];
  for(let i=0;i<bytesOut.length;i+=24576)encoded.push(btoa(String.fromCharCode(...bytesOut.subarray(i,i+24576))));
  const tick=encoded.join('');
  const compressed=tick.length>12000;
  let value=tick;
  if(compressed){
   const stream=new Blob([tick]).stream().pipeThrough(new CompressionStream('gzip'));
   const raw=new Uint8Array(await new Response(stream).arrayBuffer()),chunks=[];
   for(let i=0;i<raw.length;i+=24576)chunks.push(btoa(String.fromCharCode(...raw.subarray(i,i+24576))));
   value=chunks.join('');
  }
  state.result={...__SRPadMeta(value,id),status:'READY',codec:compressed?'gzip':'plain'};
 })().catch(e=>{state.result={status:'ERROR',message:String(e.message||e)}});
 return 'STARTED';
}

'@
$wrapper="return startTransfer('"+$id+"',"+($last+1)+","+$packet.Length+",'"+$inline+"');}"
if($hydrate -and (Test-Path -LiteralPath $flag)){Remove-Item -LiteralPath $flag}
Set-Progress 'FRAME_READY' ('cycle '+[string]$padEngineCycle+'; '+$packet.Length+' Base64 chars; '+($last+1)+' transfer chunks')
try{Add-SRJournal $dir @{at=[DateTime]::UtcNow.ToString('o');event='FRAME_TIMING';cycle=[int]$padEngineCycle;elapsedMs=$clock.ElapsedMilliseconds;fullEngine=$hydrate;scriptChars=$source.Length+$meta.Length+$wrapper.Length;inputChars=$packet.Length;chunks=($last+1)}}catch{}
Write-SRAtomic (Join-Path $dir 'frame-sent.json') (ConvertTo-Json -InputObject @{at=[datetime]::UtcNow.ToString('o');id=$id} -Compress)
@{status='READY';id=$id;lastIndex=$last;length=$packet.Length;hash=$hash;script=("function ExecuteScript() {`n"+$source+"`n"+$meta+"`n"+$wrapper)}|ConvertTo-Json -Depth 4 -Compress
}catch{@{status='ERROR';message=$_.Exception.Message}|ConvertTo-Json -Compress}
