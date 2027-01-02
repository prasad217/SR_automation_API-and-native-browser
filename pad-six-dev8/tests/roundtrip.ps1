# Only a local selector, temporary files and synthetic environments.
param([string]$Root,[string]$Ready,[switch]$SelectorOnly)
$ErrorActionPreference='Stop'
$env:LOCALAPPDATA=$Root
$dest=Join-Path $Root 'SR_Universal/Runtime/v1.5.1-dev8.2'
[void][IO.Directory]::CreateDirectory($dest)
Copy-Item "$PSScriptRoot/../runtime/*" $dest
function Start-Process($FilePath,$ArgumentList){if($ArgumentList){[IO.File]::WriteAllText($Ready,$ArgumentList[1])}}
function Exchange($key,$value){
 $file=Join-Path $env:LOCALAPPDATA $key
 [IO.File]::WriteAllText("$file.tmp",$value)
 [IO.File]::Move("$file.tmp",$file)
 $deadline=[datetime]::UtcNow.AddSeconds(30)
 while(!(Test-Path "$file.reply")){if([datetime]::UtcNow -gt $deadline){throw "timeout $key"}; Start-Sleep -Milliseconds 20}
 return [IO.File]::ReadAllText("$file.reply")
}
$global:roundTripSequence=0
function Invoke-WebRequest($Uri,$Method,$Headers,$Body,$UseBasicParsing,$TimeoutSec,$MaximumRedirection,$ErrorAction,$ContentType){
 if($Body -is [byte[]]){$Body=[Text.Encoding]::UTF8.GetString($Body)}
 $global:roundTripSequence++
 $q=@{method=$Method;path=([uri]$Uri).AbsolutePath;body=$Body}
 if($SelectorOnly -and $Method -eq 'PUT' -and $Body -match 'RejectSample'){$global:roundTripSequence--;return @{StatusCode=400;Content='{}';RawContentLength=2}}
 $content=Exchange "api$global:roundTripSequence"  (ConvertTo-Json -InputObject $q -Compress)
 return @{StatusCode=200;Content=$content;RawContentLength=$content.Length}
}
$boot=(& "$dest/WorkbookReader_BootJson.ps1")|ConvertFrom-Json
if($SelectorOnly -and $boot.status -eq 'CANCELLED'){exit 0}
if($boot.status -ne 'READY'){throw ($boot|ConvertTo-Json -Compress)}
if($boot.plannerUrl -cne [IO.File]::ReadAllText($Ready)){throw 'Incorrect tab URL'}
$dir=$boot.runDir
$step=(& "$dest/LibraryLookupEngine_BootSyncJson.ps1" $dir $boot.frameB64)|ConvertFrom-Json
if($step.status -ne 'READY'){throw $step.message}
. "$dest/windows.ps1"
for($i=1;$i -le 40;$i++){
 $packet=(& "$dest/LibraryLookupEngine_LibraryPacketJson.ps1" $dir $i)|ConvertFrom-Json
 if($packet.status -ne 'READY' -or $packet.lastIndex -ne -1){throw "packet $i $($packet.message)"}
 $payload=Exchange "tick$i" $packet.script
 $tick=ConvertFrom-SRB64 $payload
 if(!$tick.frame.settings.policy.studio -and $tick.frame.settings.mode -ne 'Analyze' -and $tick.kind -eq 'APPROVAL' -and @($tick.frame.plan.ops|Where-Object {$_.status -eq 'READY'}).Count){
  # Fixed synthetic approval fixture only. No browser, no outbound transport.
  $f=$tick.frame
  $expectedId=if($env:SR_TEST_MAPPED -eq '1'){'0123456789abcdef01234567'}else{'demo123'}
  if($f.settings.tenantId -cne $expectedId -or $f.runDir -cne $dir -or $f.phase -ne 'APPROVAL' -or $f.settings.mode -notin @('Create','Update')){throw 'Invalid test plan'}
  Save-SRContext $f
  Write-SRReport $f $null ([IO.File]::ReadAllText("$dest/dashboard.html"))
  $f.phase='EXECUTE';$f.approvedFingerprint=$f.plan.fingerprint;$f.trace=@();$f.cursor=0
  Enter-SRTenantLock $f
  Save-SRCheckpoint $f
  continue
 }
 $result=(& "$dest/ReportEngine_ControlJson.ps1" $dir $packet.id 'tick' $payload.Length -1 $payload $i 'plain' $packet.id)|ConvertFrom-Json
 if($result.status -eq 'REQUEST'){
  $d=(& "$dest/DispatchRequest_DispatchPacketJson.ps1" $dir)|ConvertFrom-Json
  if($d.status -ne 'READY'){throw $d.message}
  $response=Exchange "send$i" (ConvertTo-Json -InputObject $tick.request -Depth 80 -Compress)
  $result=(& "$dest/DispatchRequest_ControlJson.ps1" $dir $d.id 'response' $response.Length -1 $response $d.nonce 'True')|ConvertFrom-Json
 }
 if($result.status -eq 'CONTINUE'){continue}
 if($result.status -notmatch '^(FINISHED|NO WRITES|ANALYSIS ONLY)'){throw "cycle $i $($result.status) $($result.message)"}
 $r=Get-Content "$dir/report.json" -Encoding UTF8 -Raw|ConvertFrom-Json
 if(!$r.finishedAt){throw 'Missing report completion'}
 [IO.File]::WriteAllText("$Root/done",(ConvertTo-Json -InputObject $r.records -Depth 40))
 exit 0
}
throw 'Cycle limit'

