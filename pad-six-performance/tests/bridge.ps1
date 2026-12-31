# Test adapter only. Approval is simulated on an isolated synthetic checkpoint.
$ErrorActionPreference='Stop'
$rt=Join-Path $env:LOCALAPPDATA 'SR_Universal/Runtime/v1.4.6-api4.4'
$run=Join-Path $env:LOCALAPPDATA 'fixture'
. (Join-Path $rt 'windows.ps1')
while($null -ne ($line=[Console]::ReadLine())){
 try{
  $value=$line|ConvertFrom-Json
  $values=@($value.params)
  switch($value.action){
   'Fixture' {
    $f=Get-Content -LiteralPath (Join-Path $run 'fixture.json') -Raw|ConvertFrom-Json
    if($f.runId -cne 'synthetic' -or $f.runDir -cne $run -or $f.settings.tenantId -cne 'tenant-fixture' -or $f.settings.publicApi){throw 'Bad mock'}
    Save-SRContext $f
    Save-SRCheckpoint $f
    $msg='{"ok":true}'
   }
   'Packet' {$msg=& "$rt/LibraryLookupEngine_LibraryPacketJson.ps1" $run @values}
   'Report' {$msg=& "$rt/ReportEngine_ControlJson.ps1" $run @values}
   'Receipt' {$msg=& "$rt/DispatchRequest_ControlJson.ps1" $run @values}
   'Append' {$msg=& "$rt/DispatchRequest_AppendJson.ps1" $run @values}
   'TickAppend' {$msg=& "$rt/ReportEngine_AppendJson.ps1" $run @values}
   'Upload' {$msg=& "$rt/LibraryLookupEngine_UploadJson.ps1" $run @values}
   default {throw 'Bad action'}
  }
  [Console]::WriteLine([string]$msg)
 }catch{[Console]::WriteLine((ConvertTo-Json @{status='ERROR';message=$_.Exception.Message} -Compress))}
}
