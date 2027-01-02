# Only a local selector, temporary files and synthetic environments.
param([string]$Root,[string]$Ready)
$ErrorActionPreference='Stop'
$env:LOCALAPPDATA=$Root
$dest=Join-Path $Root 'SR_Universal/Runtime/v1.5.1-dev8.2'
[void][IO.Directory]::CreateDirectory($dest)
Copy-Item "$PSScriptRoot/../runtime/*" $dest
function Start-Process($FilePath,$ArgumentList){if($ArgumentList){[IO.File]::WriteAllText($Ready,$ArgumentList[1])}}
function Invoke-WebRequest {throw 'Offline test. No external calls permitted.'}
$boot=(& "$dest/WorkbookReader_BootJson.ps1")|ConvertFrom-Json
if($boot.status -ne 'READY'){throw ($boot|ConvertTo-Json -Compress)}
$dir=$boot.runDir
$step=(& "$dest/LibraryLookupEngine_BootSyncJson.ps1" $dir $boot.frameB64)|ConvertFrom-Json
if($step.status -ne 'READY'){throw $step.message}

$script:serial=0
function Exchange($command){
 if(!$step.mailbox){throw 'Persistent worker startup failed'}
 $script:serial++
 $file=Join-Path $step.mailbox 'inbox'
 $reply=Join-Path $step.mailbox 'reply'
 [IO.File]::WriteAllText($reply,'WAIT',[Text.Encoding]::UTF8)
 [IO.File]::WriteAllText($file,($command+'|END'),[Text.Encoding]::UTF8)
 for($i=0;$i -lt 400;$i++){
   Start-Sleep -Milliseconds 50
   # A Windows replace can transiently lock the response. Poll again without resending.
   try{$data=[IO.File]::ReadAllText($reply)}catch [IO.IOException]{continue}
   if($data -ne 'WAIT'){return $data|ConvertFrom-Json}
 }
 throw 'Worker timeout'
}
$first=Get-Content "$dir/checkpoint.json" -Raw|ConvertFrom-Json
$before=Get-Content $first.contextFile -Raw|ConvertFrom-Json
if(!$first.deferredWorkbook -or $before.workbook){throw 'Unexpected eager workbook read'}
# Simulate passing PAD attachment and visible tenant checks.
if($env:SR_TEST_WORKER -eq '1'){$packet=Exchange "LibraryLookupEngine_LibraryPacketJson|1"}else{$packet=(& "$dest/LibraryLookupEngine_LibraryPacketJson.ps1" $dir 1)|ConvertFrom-Json}
if($packet.status -ne 'READY'){throw $packet.message}
$second=Get-Content "$dir/checkpoint.json" -Raw|ConvertFrom-Json
$after=Get-Content $second.contextFile -Raw|ConvertFrom-Json
if($second.deferredWorkbook -or $after.workbook.sheets.Count -ne 1){throw 'Preflight failed to parse the workbook'}
if($env:SR_STRESS_BOOK){
 $parts=@()
 for($i=0;$i -le $packet.lastIndex;$i+=8){
  if($env:SR_TEST_WORKER -eq '1'){$batch=Exchange "LibraryLookupEngine_UploadJson|$($packet.id)|$i|$($packet.length)|$($packet.hash)"}
  else{$batch=(& "$dest/LibraryLookupEngine_UploadJson.ps1" $dir $packet.id $i $packet.length $packet.hash)|ConvertFrom-Json}
  if($batch.status -ne 'READY'){throw $batch.message}
  $parts+=$batch.scripts
 }
 [IO.File]::WriteAllText("$Root/upload.json",(ConvertTo-Json -InputObject $parts -Compress))
}
$packet.script | Set-Content (Join-Path $Root 'script.js') -Encoding utf8
[IO.File]::WriteAllText((Join-Path $Root 'staged'),$dir)
$until=[datetime]::UtcNow.AddSeconds(100)
while(!(Test-Path "$Root/tick")){if([datetime]::UtcNow -gt $until){throw 'Planner timeout'};Start-Sleep -Milliseconds 50}
$payload=[IO.File]::ReadAllText("$Root/tick")
if($env:SR_STRESS_BOOK){
 $last=[int][Math]::Ceiling($payload.Length/12000.0)-1
 $batch=''
 for($i=0;$i -le $last;$i++){
  $batch+='.'+$payload.Substring($i*12000,[math]::Min(12000,$payload.Length-$i*12000))
  if($env:SR_TEST_WORKER -ne '1' -or $batch.Length -ge 96000 -or $i -eq $last){
   if($env:SR_TEST_WORKER -eq '1'){$ack=Exchange "ReportEngine_AppendJson|$($packet.id)|tick|$i|$($payload.Length)|$batch"}
   else{$ack=(& "$dest/ReportEngine_AppendJson.ps1" $dir $packet.id tick $i $payload.Length $batch)|ConvertFrom-Json}
   if($ack.status -ne 'READY'){throw $ack.message}
   $batch=''
  }
 }
 if($env:SR_TEST_WORKER -eq '1'){$result=Exchange "ReportEngine_ControlJson|$($packet.id)|tick|$($payload.Length)|$last||1|gzip|$($packet.id)"}
 else{$result=(& "$dest/ReportEngine_ControlJson.ps1" $dir $packet.id tick $payload.Length $last '' 1 gzip $packet.id)|ConvertFrom-Json}
}else{
if($env:SR_TEST_WORKER -eq '1'){$result=Exchange "ReportEngine_ControlJson|$($packet.id)|tick|$($payload.Length)|-1|$payload|1|plain|$($packet.id)"}else{$result=(& "$dest/ReportEngine_ControlJson.ps1" $dir $packet.id 'tick' $payload.Length -1 $payload 1 'plain' $packet.id)|ConvertFrom-Json}
}
if($result.status -ne 'REQUEST'){throw ($result|ConvertTo-Json -Compress)}
if($env:SR_TEST_WORKER -eq '1'){$dispatch=Exchange "DispatchRequest_DispatchPacketJson"}else{$dispatch=(& "$dest/DispatchRequest_DispatchPacketJson.ps1" $dir)|ConvertFrom-Json}
if($dispatch.status -ne 'READY'){throw $dispatch.message}
$response=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('{"status":200,"body":[]}'))
if($env:SR_TEST_WORKER -eq '1'){$accepted=Exchange "DispatchRequest_ControlJson|$($dispatch.id)|response|$($response.Length)|-1|$response|$($dispatch.nonce)|True"}else{$accepted=(& "$dest/DispatchRequest_ControlJson.ps1" $dir $dispatch.id 'response' $response.Length -1 $response $dispatch.nonce 'True')|ConvertFrom-Json}
if($accepted.status -ne 'CONTINUE'){throw ($accepted|ConvertTo-Json -Compress)}
if($env:SR_TEST_WORKER -eq '1'){$packet=Exchange "LibraryLookupEngine_LibraryPacketJson|2"}else{$packet=(& "$dest/LibraryLookupEngine_LibraryPacketJson.ps1" $dir 2)|ConvertFrom-Json}
if($packet.status -ne 'READY'){throw $packet.message}
[IO.File]::WriteAllText("$Root/next.tmp",$packet.script)
[IO.File]::Move("$Root/next.tmp","$Root/next")
while(!(Test-Path "$Root/tick2")){if([datetime]::UtcNow -gt $until){throw 'Second timeout'};Start-Sleep -Milliseconds 50}
$payload=[IO.File]::ReadAllText("$Root/tick2")
if($env:SR_TEST_WORKER -eq '1'){$result=Exchange "ReportEngine_ControlJson|$($packet.id)|tick|$($payload.Length)|-1|$payload|2|plain|$($packet.id)"}else{$result=(& "$dest/ReportEngine_ControlJson.ps1" $dir $packet.id 'tick' $payload.Length -1 $payload 2 'plain' $packet.id)|ConvertFrom-Json}
if($result.status -notlike 'ANALYSIS ONLY*'){throw ($result|ConvertTo-Json -Compress)}
Write-Output $result.status

if($env:SR_TEST_WORKER -eq '1'){
 $events=@(Get-Content "$dir/journal.jsonl"|ForEach-Object{$_|ConvertFrom-Json}|Where-Object{$_.event -eq 'WORKER_TIMING'})
 if($env:SR_STRESS_BOOK){if($events.Count -le 6){throw 'Missing transfers'};Write-Output ('Worker operations '+$events.Count);return}
 if($events.Count -ne 6){throw 'Expected six persistent operations'}
 Write-Output 'Six operations finished on a single resident PowerShell worker'
}
