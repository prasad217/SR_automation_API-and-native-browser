# This page is a local, read-only view. All decisions still go through the one-time
# loopback listener with the exact origin, route, expiry and explicit user input.
function Initialize-SRMonitor($Frame){
 $dir=$Frame.runDir
 $html=@'
__RUN_MONITOR_HTML__
'@
 $api=if($Frame.settings.publicApi){'API '+(Get-SRApiIdentifier $Frame.settings)}else{''}
 $browser=if($Frame.settings.internalApproved){'Browser '+$(if($Frame.settings.tenantId){$Frame.settings.tenantId}else{$Frame.settings.target.label})}else{''}
 $meta=(@($Frame.settings.mode,$api,$browser,($Frame.settings.modules -join ', '),($Frame.settings.policy.studio -join ', '))|Where-Object{$_}) -join '  /  '
 $info=@{run=$Frame.runId;start=[datetime]::UtcNow.ToString('o');meta=$meta}
 Write-SRAtomic (Join-Path $dir 'run-info.json') (ConvertTo-Json -InputObject $info -Compress)
 Write-SRAtomic (Join-Path $dir 'run.html') $html
 Set-SRRunStatus $dir 'ATTACH_CHROME' 'Connecting to the selected Chrome tab. No workbook rows have been read yet.'
}
function Set-SRRunStatus($Directory,[string]$Stage,[string]$Detail='',[string]$Link='',[string]$Until=''){
 $infoPath=Join-Path $Directory 'run-info.json'
 if(![IO.File]::Exists($infoPath)){return}
 try{
  $info=[IO.File]::ReadAllText($infoPath)|ConvertFrom-Json
  $labels=@{ATTACH_CHROME='Connecting to Chrome';READ_WORKBOOK='Reading workbook';PREPARE_FRAME='Preparing workbook data';FRAME_READY='Sending data to the browser';UPLOAD='Transferring workbook data';RECEIVE='Receiving browser results';PROCESS_TICK='Validating results';REQUEST='Preparing next request';CONTINUE='Continuing the plan';REQUEST_RECEIPT='Checking response';DISPATCH_REQUEST='Running browser request';PUBLIC_READ='Reading public API';PUBLIC_WRITE='Sending approved API change';RESOLVE='Workbook choices needed';APPROVAL='Review changes before saving';RESUMING='Processing your decision';ERROR='Processing stopped';CANCELLED='Cancelled'}
  $title=if($labels[$Stage]){$labels[$Stage]}else{$Stage}
  $kind=if($Link){'wait'}elseif($Stage -match '^(ERROR|HALTED|CANCELLED|CHECK WORKBOOK)'){'error'}elseif($Stage -match '^(COMPLETE|ANALYSIS ONLY|NO WRITES|FINISHED /)'){'done'}else{'active'}
  $now=[datetime]::UtcNow.ToString('o')
  $dest=Join-Path $Directory 'run-state.js'
  $history=@()
  if($Stage -ne 'ATTACH_CHROME' -and [IO.File]::Exists($dest)){
   try{
    $line=[IO.File]::ReadAllText($dest)
    if($line -cmatch "^window.srStatus\('([A-Za-z0-9+/=]+)'\);$"){$history=@((ConvertFrom-SRB64 $Matches[1]).events|Select-Object -First 6)}
   }catch{}
  }
  if($history.Count -and $history[0].stage -eq $title){$history=@($history|Select-Object -Skip 1)}
  $info|Add-Member -NotePropertyMembers @{stage=$title;at=$now;detail=$Detail;kind=$kind;end=($kind -in @('done','error'));link=$Link;until=$Until;action=$(if($Stage -eq 'APPROVAL'){'Review plan'}else{'Resolve choices'});events=(@(@{stage=$title;at=$now})+$history);report=[IO.File]::Exists((Join-Path $Directory 'dashboard.html'));timing=[IO.File]::Exists((Join-Path $Directory 'timing.html'))}
  $js="window.srStatus('"+(ConvertTo-SRB64 $info)+"');"
  for($i=0;$i -lt 8;$i++){
   try{Write-SRAtomic $dest $js;return}catch [IO.IOException]{Start-Sleep -Milliseconds 60}
  }
  throw 'Run status file unavailable.'
 }catch{
  if($Link -or $Stage -eq 'ATTACH_CHROME'){throw 'Unable to publish the local review page. No approval was recorded.'}
 }
}
function Confirm-StudioPlan([string]$Message,$Directory,$Plan){
 $rows=@(foreach($op in $Plan.ops){@{module=[string]$op.module;name=[string]$op.name;operation=[string]$op.operation;status=[string]$op.status}})
 $approval=@{message=$Message;rows=$rows;token=[guid]::NewGuid().ToString('N')}
 $answer=Show-SRResolution $approval $Directory -Approval
 return ($null -ne $answer -and $answer.approve -eq $true)
}
