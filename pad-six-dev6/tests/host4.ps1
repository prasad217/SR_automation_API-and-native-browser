# Only a local selector, temporary files and synthetic environments.
param([string]$Root,[string]$Ready)
$ErrorActionPreference='Stop'
$env:LOCALAPPDATA=$Root
$dest=Join-Path $Root 'SR_Universal/Runtime/v1.5.1-dev6'
[void][IO.Directory]::CreateDirectory($dest)
Copy-Item "$PSScriptRoot/../runtime/*" $dest
function Start-Process($FilePath,$ArgumentList){if($ArgumentList){[IO.File]::WriteAllText($Ready,$ArgumentList[1])}}
function Invoke-WebRequest {throw 'Offline test. No external calls permitted.'}
$boot=(& "$dest/WorkbookReader_BootJson.ps1")|ConvertFrom-Json
if($boot.status -ne 'READY'){throw ($boot|ConvertTo-Json -Compress)}
$dir=$boot.runDir
$step=(& "$dest/LibraryLookupEngine_BootSyncJson.ps1" $dir $boot.frameB64)|ConvertFrom-Json
if($step.status -ne 'READY'){throw $step.message}
$first=Get-Content "$dir/checkpoint.json" -Raw|ConvertFrom-Json
$before=Get-Content $first.contextFile -Raw|ConvertFrom-Json
if(!$first.deferredWorkbook -or $before.workbook){throw 'Unexpected eager workbook read'}
# Simulate passing PAD attachment and visible tenant checks.
$packet=(& "$dest/LibraryLookupEngine_LibraryPacketJson.ps1" $dir 1)|ConvertFrom-Json
if($packet.status -ne 'READY'){throw $packet.message}
$second=Get-Content "$dir/checkpoint.json" -Raw|ConvertFrom-Json
$after=Get-Content $second.contextFile -Raw|ConvertFrom-Json
if($second.deferredWorkbook -or $after.workbook.sheets.Count -ne 1){throw 'Preflight failed to parse the workbook'}
$packet.script | Set-Content (Join-Path $Root 'script.js') -Encoding utf8
[IO.File]::WriteAllText((Join-Path $Root 'staged'),$dir)
$until=[datetime]::UtcNow.AddSeconds(20)
while(!(Test-Path "$Root/tick")){if([datetime]::UtcNow -gt $until){throw 'Planner timeout'};Start-Sleep -Milliseconds 50}
$payload=[IO.File]::ReadAllText("$Root/tick")
$result=(& "$dest/ReportEngine_ControlJson.ps1" $dir $packet.id 'tick' $payload.Length -1 $payload 1 'plain' $packet.id)|ConvertFrom-Json
if($result.status -ne 'REQUEST'){throw ($result|ConvertTo-Json -Compress)}
$dispatch=(& "$dest/DispatchRequest_DispatchPacketJson.ps1" $dir)|ConvertFrom-Json
if($dispatch.status -ne 'READY'){throw $dispatch.message}
$response=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('{"status":200,"body":[]}'))
$accepted=(& "$dest/DispatchRequest_ControlJson.ps1" $dir $dispatch.id 'response' $response.Length -1 $response $dispatch.nonce 'True')|ConvertFrom-Json
if($accepted.status -ne 'CONTINUE'){throw ($accepted|ConvertTo-Json -Compress)}
$packet=(& "$dest/LibraryLookupEngine_LibraryPacketJson.ps1" $dir 2)|ConvertFrom-Json
if($packet.status -ne 'READY'){throw $packet.message}
[IO.File]::WriteAllText("$Root/next.tmp",$packet.script)
[IO.File]::Move("$Root/next.tmp","$Root/next")
while(!(Test-Path "$Root/tick2")){if([datetime]::UtcNow -gt $until){throw 'Second timeout'};Start-Sleep -Milliseconds 50}
$payload=[IO.File]::ReadAllText("$Root/tick2")
$result=(& "$dest/ReportEngine_ControlJson.ps1" $dir $packet.id 'tick' $payload.Length -1 $payload 2 'plain' $packet.id)|ConvertFrom-Json
if($result.status -notlike 'ANALYSIS ONLY*'){throw ($result|ConvertTo-Json -Compress)}
Write-Output $result.status
