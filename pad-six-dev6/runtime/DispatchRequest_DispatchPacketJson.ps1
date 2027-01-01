param([string]$padRunFolder)
$ErrorActionPreference='Stop'
try{
$dir=$padRunFolder
$dir=[IO.Path]::GetFullPath($dir)
if(!(Test-Path -LiteralPath $dir -PathType Container)){throw 'Run directory missing.'}
$runtime=Join-Path $env:LOCALAPPDATA 'SR_Universal\Runtime\v1.5.1-dev6'
function Get-SRVerifiedFile([string]$Name,[string]$Expected){
 $p=Join-Path $runtime $Name
 if(!(Test-Path -LiteralPath $p -PathType Leaf)){throw ('Missing runtime file: '+$Name)}
 if((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant() -ne $Expected){throw ('Runtime SHA-256 differs: '+$Name)}
 return $p
}
. (Get-SRVerifiedFile 'windows.ps1' '228aaa5cb5fe4d0a8ee5ad38b978e38411ed5b389fdb9564d99f66fac97826e0')
function Read-Checkpoint {
 $p=Join-Path $dir 'checkpoint.json'
 $f=Get-Content -LiteralPath $p -Raw -Encoding UTF8|ConvertFrom-Json
 if($f.version -ne '1.5.1-dev6' -or !$f.runId -or [IO.Path]::GetFullPath([string]$f.runDir) -ine $dir){throw 'Run checkpoint identity differs.'}
 return $f
}
function Set-Progress([string]$Stage,[string]$Detail){
 Write-SRAtomic (Join-Path $dir 'progress.json') (ConvertTo-Json -InputObject @{stage=$Stage;detail=$Detail;updatedAt=[DateTime]::UtcNow.ToString('o')} -Compress)
}

$f=Read-Checkpoint;$pending=@($f.trace)[-1]
if(!$pending -or !$pending.request -or !$pending.nonce -or $null -ne $pending.response){throw 'No pending request in checkpoint; no request dispatched.'}
if($pending.request.transport -cne 'browser' -or $pending.request.write -isnot [bool]){throw 'Invalid dispatch route.'}
if($pending.request.write){Assert-SRWriteRoute $f $pending.request}
elseif($pending.request.method -cnotin @('GET','LOOKUP')){throw 'Expected a read.'}
if($f.phase -eq 'EXECUTE'){Enter-SRTenantLock $f}
Write-SRAtomic (Join-Path $dir 'dispatch-start.json') (ConvertTo-Json -InputObject @{at=[DateTime]::UtcNow.ToString('o');nonce=$pending.nonce} -Compress)
Set-Progress 'DISPATCH_REQUEST' ([string]$pending.request.tag)
$id=[Guid]::NewGuid().ToString('N')
$mini=@{runId=$f.runId;objectKey=$f.objectKey;workerId=$f.workerId;trace=@(@{nonce=$pending.nonce})}
$source=[IO.File]::ReadAllText((Get-SRVerifiedFile 'DispatchRequest.js' '2cef91709b1cf7df84b1787dd5974b20f1317e561916af9a224c1ccc2885b0c3'),[Text.Encoding]::UTF8)
$source=$source.Replace('__SR_FRAME_PACKET__',(ConvertTo-SRB64 $mini)).Replace('__SR_REQUEST_PACKET__',(ConvertTo-SRB64 $pending.request)).Replace('function ExecuteScript() {','function __SRPadDispatch() {')
$meta=@'
function __SRPadMeta(value,id){if(typeof value!=='string'||value.length<1||value.length>67108864||!/^[A-Za-z0-9+/]+={0,2}$/.test(value))throw Error('Invalid or oversized automation packet.');if(value.length<=12000){delete window.__SRPadOutput;return {id,length:value.length,lastIndex:-1,inlineB64:value};}window.__SRPadOutput={id,value};return {id,length:value.length,lastIndex:Math.ceil(value.length/12000)-1,inlineB64:''};}
function receive(id,nonce){
 const prev=window.__srFastResponse,pending='{"pending":true}';
 if(prev&&prev.id===id)return prev.result||pending;
 const r=JSON.parse(__SRPadDispatch());
 if(r.pending)return pending;
 const value=r.responseB64;
 const finish=x=>JSON.stringify({pending:false,...__SRPadMeta(x,id)});
 if(value.length<=12000||typeof CompressionStream!=='function'||!globalThis.crypto?.subtle)return finish(value);
 if(value.length>67108864)throw Error('Response too large');
 const state=window.__srFastResponse={id,result:null};
 (async()=>{
  const bytes=Uint8Array.from(atob(value),c=>c.charCodeAt(0));
  const stream=new Blob([bytes]).stream().pipeThrough(new CompressionStream('gzip'));
  const packed=new Uint8Array(await new Response(stream).arrayBuffer());
  if(window.__srFastResponse!==state)return;
  if(100+4*Math.ceil(packed.length/3)>=value.length){state.result=finish(value);return;}
  const digest=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',bytes)),v=>v.toString(16).padStart(2,'0')).join('');
  if(window.__srFastResponse!==state)return;
  const chunks=['GZ01',nonce,digest];
  for(let i=0;i<packed.length;i+=24576)chunks.push(btoa(String.fromCharCode(...packed.subarray(i,i+24576))));
  state.result=finish(chunks.join(''));
 })().catch(()=>{if(window.__srFastResponse===state)state.result=finish(value);});
 return pending;
}
'@
if($pending.nonce -cnotmatch '^[a-f0-9]{32}$'){throw 'Invalid pending nonce'}
$wrapper="return receive('"+$id+"','"+$pending.nonce+"');}"
@{status='READY';id=$id;nonce=$pending.nonce;script=("function ExecuteScript() {`n"+$source+"`n"+$meta+"`n"+$wrapper)}|ConvertTo-Json -Depth 4 -Compress
}catch{@{status='ERROR';message=$_.Exception.Message}|ConvertTo-Json -Compress}
