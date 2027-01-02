param([string]$padRunFolder,[string]$padReceiveId,[string]$padReceiveKind,[string]$padReceiveLength,[string]$padReceiveLastIndex,[string]$padReceiveInline,[string]$padPendingNonce,[string]$padResponseReady)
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
. (Get-SRVerifiedFile 'windows.ps1' '81a101b5e4eabfb724d6e38b8499c85f405bea40693936ef71e360d31060125a')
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

function Read-OutputPacket {
 $id=$padReceiveId;$kind=$padReceiveKind;$length=[int]$padReceiveLength;$last=[int]$padReceiveLastIndex
 if($length -lt 1 -or $length -gt 67108864){throw 'Output packet outside supported size.'}
 if($last -lt 0){$b64=$padReceiveInline}else{$p=PacketPath $id $kind;$b64=[IO.File]::ReadAllText($p,[Text.Encoding]::ASCII)}
 if($b64.Length -ne $length -or $b64 -cnotmatch '^[A-Za-z0-9+/]+={0,2}$'){throw 'Incomplete automation response packet.'}
 return $b64
}
function Remove-OutputPacket {
 if([int]$padReceiveLastIndex -ge 0){$p=PacketPath $padReceiveId $padReceiveKind;if(Test-Path -LiteralPath $p -PathType Leaf){Remove-Item -LiteralPath $p -Force}}
}

$f=Read-Checkpoint;$pending=@($f.trace)[-1]
if(!$pending -or $pending.nonce -cne $padPendingNonce -or $null -ne $pending.response){throw 'Pending request changed; do not repeat a save.'}
if($padResponseReady -eq 'True'){$response=Read-OutputPacket}
else{$response='eyJzdGF0dXMiOiAwLCAiYm9keSI6IHsibWVzc2FnZSI6ICJCb3VuZGVkIHRyYW5zcG9ydCBwb2xsaW5nIGV4cGlyZWQuIFJlY29uY2lsZSBhbnkgd3JpdGUuIn19'}
$wireChars=$response.Length
if($response.StartsWith('GZ01')){
 if($wireChars -le 100 -or $response.Substring(4,32) -cne $padPendingNonce){throw 'Wrong receipt nonce'}
 $expected=$response.Substring(36,64)
 $inputStream=[IO.MemoryStream]::new([Convert]::FromBase64String($response.Substring(100)),$false)
 $gz=[IO.Compression.GZipStream]::new($inputStream,[IO.Compression.CompressionMode]::Decompress)
 $raw=[IO.MemoryStream]::new()
 $sha=[Security.Cryptography.SHA256]::Create()
 try{
  $block=New-Object byte[] 65536
  while(($count=$gz.Read($block,0,$block.Length)) -gt 0){
   if($raw.Length+$count -gt 50331648){throw 'Expanded receipt too large'}
   $raw.Write($block,0,$count)
  }
  $bytes=$raw.ToArray()
  if(([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','') -ine $expected){throw 'Receipt digest differs'}
  $response=[Convert]::ToBase64String($bytes)
 }finally{$sha.Dispose();$raw.Dispose();$gz.Dispose();$inputStream.Dispose()}
}
$script:SRCheckpointMs=0
$result=Invoke-SRCompleteRequest '' $response $f
if($padResponseReady -eq 'True'){Remove-OutputPacket}
try{
 $began=Get-Content -LiteralPath (Join-Path $dir 'dispatch-start.json') -Raw -Encoding UTF8|ConvertFrom-Json
 $took=if($began.nonce -ceq $padPendingNonce){[long]([DateTime]::UtcNow-(ConvertTo-SRUtc $began.at)).TotalMilliseconds}else{$null}
 Add-SRJournal $dir @{at=[DateTime]::UtcNow.ToString('o');event='TRANSFER_STATS';tag=$pending.request.tag;checkpointMs=$script:SRCheckpointMs;elapsedMs=$took;wireChars=$wireChars;plainChars=$response.Length;chunks=([int]$padReceiveLastIndex+1)}}catch{}
$result.frameB64=''
Set-Progress 'REQUEST_RECEIPT' ([string]$pending.request.tag)
$result|ConvertTo-Json -Depth 10 -Compress
}catch{@{status='ERROR';message=$_.Exception.Message}|ConvertTo-Json -Compress}
