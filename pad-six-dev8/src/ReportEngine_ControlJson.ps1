param([string]$padRunFolder,[string]$padReceiveId,[string]$padReceiveKind,[string]$padReceiveLength,[string]$padReceiveLastIndex,[string]$padReceiveInline,[string]$padEngineCycle,[string]$padTickCodec,[string]$padLibraryTransferId)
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
 if($length -lt 1 -or $length -gt 536870912){throw 'Output packet outside supported size.'}
 if($last -lt 0){$b64=$padReceiveInline}else{$p=PacketPath $id $kind;$b64=[IO.File]::ReadAllText($p,[Text.Encoding]::ASCII)}
 if($b64.Length -ne $length -or $b64 -cnotmatch '^[A-Za-z0-9+/]+={0,2}$'){throw 'Incomplete automation response packet.'}
 return $b64
}
function Remove-OutputPacket {
 if([int]$padReceiveLastIndex -ge 0){$p=PacketPath $padReceiveId $padReceiveKind;if(Test-Path -LiteralPath $p -PathType Leaf){Remove-Item -LiteralPath $p -Force}}
}

$script:SRCheckpointMs=0
$arrival=[datetime]::UtcNow;$processClock=[Diagnostics.Stopwatch]::StartNew()
Set-Progress 'PROCESS_TICK' ('cycle '+[string]$padEngineCycle)
$b64=Read-OutputPacket
if($padTickCodec -eq 'gzip'){
 $mem=[IO.MemoryStream]::new([Convert]::FromBase64String($b64),$false)
 $gz=[IO.Compression.GZipStream]::new($mem,[IO.Compression.CompressionMode]::Decompress)
 $reader=[IO.StreamReader]::new($gz,[Text.Encoding]::ASCII)
 try{$b64=$reader.ReadToEnd()}finally{$reader.Dispose();$mem.Dispose()}
}
$tick=ConvertFrom-SRB64 $b64;$disk=Read-Checkpoint
 if($disk.settings.mode -cnotin @('Analyze','Create','Update')){throw 'Unknown mode.'}
 if($disk.settings.mode -ceq 'Analyze' -and ($tick.request.write -or $tick.frame.phase -eq 'EXECUTE' -or $disk.phase -eq 'EXECUTE')){throw 'Analyze cannot execute writes.'}
 if($tick.frame.phase -eq 'EXECUTE' -and $disk.phase -ne 'EXECUTE'){throw 'Only PAD approval can enter execution.'}
 if($tick.kind -eq 'REQUEST'){
  if($tick.request.write -isnot [bool]){throw 'Missing request classification.'}
  if(!$tick.request.write -and $tick.request.method -cnotin @('GET','LOOKUP')){throw 'Invalid read operation.'}
  if($tick.request.write){
   if($tick.frame.reconcile){throw 'Reconciliation is read-only.'}
   Assert-SRWriteRoute $disk $tick.request
  }
 }
if($tick.frame.version -cne $disk.version -or $tick.frame.workerId -cne $disk.workerId -or $tick.frame.contextHash -cne $disk.contextHash -or $tick.frame.runId -cne $disk.runId -or [IO.Path]::GetFullPath([string]$tick.frame.runDir) -ine $dir -or $tick.frame.cursor -ne $disk.cursor){throw 'Tick identity differs from saved checkpoint.'}
if($tick.kind -in @('REQUEST','OUTCOME')){
 $writes=@($disk.trace | Where-Object{$_.request.write})
 $proof=@($tick.writeReceipts | Where-Object{$null -ne $_})
 if($writes.Count -ne $proof.Count){throw 'Write receipt count differs from the local checkpoint. Reconcile before continuing.'}
 for($i=0;$i -lt $writes.Count;$i++){
  if($proof[$i] -cnotmatch '^[a-f0-9]{32}$' -or $proof[$i] -cne $writes[$i].nonce -or $null -eq $writes[$i].response){throw 'Unconfirmed or stale write receipt. Reconcile before continuing.'}
 }
}
if($null -ne $tick.frame.receipts){
 $ids=@($tick.frame.receipts)
 $saved=@($disk.trace)
 if($tick.kind -notin @('REQUEST','OUTCOME') -or !$tick.frame.bridge -or $tick.frame.phase -cne $disk.phase -or $tick.frame.workerId -cne $disk.workerId -or $tick.frame.contextHash -cne $disk.contextHash -or !$ids.Count -or $ids.Count -ne $saved.Count){throw 'Checkpoint trace identity differs'}
 for($j=0;$j -lt $ids.Count;$j++){
  if($ids[$j] -cnotmatch '^[a-f0-9]{32}$' -or $ids[$j] -cne $saved[$j].nonce -or $null -eq $saved[$j].response){throw 'Missing or stale receipt'}
 }
 $tick.frame.trace=$saved
 $tick.frame.PSObject.Properties.Remove('receipts')

}
$template=[IO.File]::ReadAllText((Get-SRVerifiedFile 'dashboard.html' 'efdfc51bc06e806c8a2eeab9fb9684eb03eae0e3698b160f8006f355fe1c7fa4'),[Text.Encoding]::UTF8)
$miss=Join-Path $dir 'cache-miss.flag'
if($tick.kind -eq 'NEED_CONTEXT'){
 if(Test-Path -LiteralPath $miss){throw 'Planner could not restore its context. Stop this run and use checkpoint recovery.'}
 Write-SRAtomic $miss $disk.runId
 Write-SRAtomic (Join-Path $dir 'transport-context-required.flag') $disk.runId
 $result=@{status='CONTINUE';frameB64=''}
}else{
 if(Test-Path -LiteralPath $miss){Remove-Item -LiteralPath $miss}
 if((ConvertTo-Json -InputObject $disk.followup -Compress -Depth 20) -cne (ConvertTo-Json -InputObject $tick.frame.followup -Compress -Depth 20)){throw 'Follow-up approval scope changed.'}
 if($disk.settings.localPreflight -ne $true -or $disk.settings.requireCompleteSets -ne $true -or $tick.frame.settings.requireCompleteSets -ne $true -or $tick.frame.settings.localPreflight -ne $true){throw 'Workbook validation policy missing.'}
 if($disk.settings.tenantId -cne $tick.frame.settings.tenantId -or $disk.settings.mode -cne $tick.frame.settings.mode){throw 'Target or operation changed.'}
 foreach($field in @('target','modules','internalApproved','publicApi','apiAuthorized','policy')){
  if($null -eq $disk.settings.$field -and $null -eq $tick.frame.settings.$field){continue}
  if($null -eq $disk.settings.$field -or $null -eq $tick.frame.settings.$field){throw 'Operation setting missing or added.'}
  if((ConvertTo-Json -InputObject $disk.settings.$field -Depth 30 -Compress) -cne (ConvertTo-Json -InputObject $tick.frame.settings.$field -Depth 30 -Compress)){throw 'The operation settings changed. Stop and inspect the checkpoint.'}
 }
 if($disk.phase -eq 'EXECUTE' -and ($tick.frame.phase -ne 'EXECUTE' -or $disk.approvedFingerprint -cne $tick.frame.approvedFingerprint)){throw 'Approved execution changed.'}
 if($tick.request.write -and ($disk.phase -ne 'EXECUTE' -or !$disk.approvedFingerprint -or $disk.settings.mode -notin @('Create','Update'))){throw 'A write requires an approved execution.'}
 if($tick.kind -eq 'APPROVAL' -and @($tick.frame.plan.ops|Where-Object{$_.status -eq 'READY' -and $_.module -eq 'question_sets' -and ($_.object.omissions -or $_.object.resolutionSkip)}).Count){throw 'A partial set cannot be approved.'}
 foreach($read in @($tick.readTimings)){
  if($read -and $read.tag -cmatch '^[a-zA-Z0-9_.:/-]{1,180}$'){
   Add-SRJournal $dir @{at=[DateTime]::UtcNow.ToString('o');event='REQUEST_RECEIPT';tag=[string]$read.tag;http=[int]$read.http;write=$false;batched=$true;elapsedMs=[long]$read.ms;cycle=[int]$padEngineCycle}
  }
 }
 $result=Invoke-SRProcessTick '' $template $tick
 # No large frame or request is returned through PAD. The original function saved the checkpoint.
 $result.frameB64='';$result.requestB64=''
}
try{
 $bridgeMs=$null
 $stamp=Join-Path $dir 'frame-sent.json'
 if([IO.File]::Exists($stamp)){
  $sent=[IO.File]::ReadAllText($stamp)|ConvertFrom-Json
  if($sent.id -ceq $padLibraryTransferId){$bridgeMs=[math]::Max(0L,([long](($arrival-(ConvertTo-SRUtc $sent.at)).TotalMilliseconds)-[long]$tick.browserMs))}
 }
 Add-SRJournal $dir @{at=[DateTime]::UtcNow.ToString('o');event='TICK_TIMING';bridgeMs=$bridgeMs;cycle=[int]$padEngineCycle;result=[string]$tick.kind;browserMs=[int]$tick.browserMs;handlerMs=$processClock.ElapsedMilliseconds;checkpointMs=$script:SRCheckpointMs;wireChars=[int]$padReceiveLength;chunks=([int]$padReceiveLastIndex+1)}}catch{}
Remove-OutputPacket
$p=PacketPath $padLibraryTransferId 'frame';if(Test-Path -LiteralPath $p -PathType Leaf){Remove-Item -LiteralPath $p -Force}
Set-Progress ([string]$result.status) ('cycle '+[string]$padEngineCycle+$(if($result.message){'; '+[string]$result.message}else{''}))
$result|ConvertTo-Json -Depth 10 -Compress
}catch{@{status='ERROR';message=$_.Exception.Message}|ConvertTo-Json -Compress}
