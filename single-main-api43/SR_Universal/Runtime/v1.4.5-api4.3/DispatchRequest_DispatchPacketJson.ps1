param([string]$padRunFolder)
$ErrorActionPreference='Stop'
try{
$dir=$padRunFolder
$dir=[IO.Path]::GetFullPath($dir)
if(!(Test-Path -LiteralPath $dir -PathType Container)){throw 'Run directory missing.'}
$runtime=Join-Path $env:LOCALAPPDATA 'SR_Universal\Runtime\v1.4.5-api4.3'
function Get-SRVerifiedFile([string]$Name,[string]$Expected){
 $p=Join-Path $runtime $Name
 if(!(Test-Path -LiteralPath $p -PathType Leaf)){throw ('Missing runtime file: '+$Name)}
 if((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant() -ne $Expected){throw ('Runtime SHA-256 differs: '+$Name)}
 return $p
}
. (Get-SRVerifiedFile 'windows.ps1' '0f2b5bc58fd7f88fd3d75b42906dda0852c0d04f8e4eeb7d4d2a9528be5718bc')
function Read-Checkpoint {
 $p=Join-Path $dir 'checkpoint.json'
 $f=Get-Content -LiteralPath $p -Raw -Encoding UTF8|ConvertFrom-Json
 if($f.version -ne '1.3.3' -or !$f.runId -or [IO.Path]::GetFullPath([string]$f.runDir) -ine $dir){throw 'Run checkpoint identity differs.'}
 return $f
}
function Set-Progress([string]$Stage,[string]$Detail){
 Write-SRAtomic (Join-Path $dir 'progress.json') (ConvertTo-Json -InputObject @{stage=$Stage;detail=$Detail;updatedAt=[DateTime]::UtcNow.ToString('o')} -Compress)
}

$f=Read-Checkpoint;$pending=@($f.trace)[-1]
if(!$pending -or !$pending.request -or !$pending.nonce -or $null -ne $pending.response){throw 'No pending request in checkpoint; no request dispatched.'}
if($f.phase -eq 'EXECUTE'){Enter-SRTenantLock $f}
Set-Progress 'DISPATCH_REQUEST' ([string]$pending.request.tag)
$id=[Guid]::NewGuid().ToString('N')
$mini=@{runId=$f.runId;objectKey=$f.objectKey;workerId=$f.workerId;trace=@(@{nonce=$pending.nonce})}
$source=[IO.File]::ReadAllText((Get-SRVerifiedFile 'DispatchRequest.js' 'fab0ff0e8d9d4e4dd0f563bc8b937438ccdc08ca5d5413b7c99c682d806f976c'),[Text.Encoding]::UTF8)
$source=$source.Replace('__SR_FRAME_PACKET__',(ConvertTo-SRB64 $mini)).Replace('__SR_REQUEST_PACKET__',(ConvertTo-SRB64 $pending.request)).Replace('function ExecuteScript() {','function __SRPadDispatch() {')
$meta=@'
function __SRPadMeta(value,id){if(typeof value!=='string'||value.length<1||value.length>67108864||!/^[A-Za-z0-9+/]+={0,2}$/.test(value))throw Error('Invalid or oversized automation packet.');if(value.length<=12000){delete window.__SRPadOutput;return {id,length:value.length,lastIndex:-1,inlineB64:value};}window.__SRPadOutput={id,value};return {id,length:value.length,lastIndex:Math.ceil(value.length/12000)-1,inlineB64:''};}
'@
$wrapper="const r=JSON.parse(__SRPadDispatch());if(r.pending)return JSON.stringify({pending:true});return JSON.stringify({pending:false,...__SRPadMeta(r.responseB64,'"+$id+"')});}"
@{status='READY';id=$id;nonce=$pending.nonce;script=("function ExecuteScript() {`n"+$source+"`n"+$meta+"`n"+$wrapper)}|ConvertTo-Json -Depth 4 -Compress
}catch{@{status='ERROR';message=$_.Exception.Message}|ConvertTo-Json -Compress}
