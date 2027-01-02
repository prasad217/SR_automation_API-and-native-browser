$ErrorActionPreference='Stop'
$dir=Join-Path ([IO.Path]::GetTempPath()) ('sr-test-wire-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($dir)
try{
 $id=[guid]::NewGuid().ToString('N')
 $append=Join-Path $PSScriptRoot '../runtime/ReportEngine_AppendJson.ps1'
 $upload=Join-Path $PSScriptRoot '../runtime/LibraryLookupEngine_UploadJson.ps1'
 $chunk='A'*12000
 function Check-ReturnBatch($idx,$value,$expect){
  $r=(& $append $dir $id tick $idx 24004 $value)|ConvertFrom-Json
  if($r.status -ne $expect){throw "Unexpected batch result $idx $($r.status) $($r.message)"}
 }
 Check-ReturnBatch 1 ('.'+$chunk) ERROR
 Check-ReturnBatch 0 ('.'+$chunk) READY
 Check-ReturnBatch 0 ('.'+$chunk) ERROR
 Check-ReturnBatch 2 '.AAAA' ERROR
 Check-ReturnBatch 1 ('.'+('A'*11999)) ERROR
 Check-ReturnBatch 1 ('.'+('A'*11999)+'!') ERROR
 Check-ReturnBatch 1 ('.'+('A'*11999)+'=') ERROR
 Check-ReturnBatch 1 ('.'+$chunk) READY
 Check-ReturnBatch 2 '.AA==' READY
 if([IO.File]::ReadAllText((Join-Path $dir "transport-tick-$id.b64")) -cne ($chunk+$chunk+'AA==')){throw 'Standalone byte mismatch'}
 $file=Join-Path $dir "transport-frame-$id.b64"
 [IO.File]::WriteAllText($file,('A'*65540))
 $hash=(Get-FileHash -LiteralPath $file).Hash
 foreach($case in @(@(0,65540,'bad'),@(0,65541,$hash),@(2,65540,$hash),@(-1,65540,$hash))){
  $result=(& $upload $dir $id $case[0] $case[1] $case[2])|ConvertFrom-Json
  if($result.status -ne 'ERROR'){throw 'Invalid upload accepted'}
 }
 $r=(& $upload $dir $id 0 65540 $hash)|ConvertFrom-Json
 if($r.scripts.Count -ne 2 -or $r.last -ne 1){throw 'Partial batch failed'}
 $j=Join-Path $dir 'journal.jsonl'
 @'
{"event":"FRAME_TIMING","cycle":1,"chunks":2,"elapsedMs":22}
{"event":"WORKER_TIMING","action":"LibraryLookupEngine_UploadJson","sequence":2,"at":"2027-01-01T00:00:00Z","elapsedMs":20}
{"event":"WORKER_TIMING","action":"LibraryLookupEngine_UploadJson","sequence":3,"at":"2027-01-01T00:00:04Z","elapsedMs":25}
{"event":"WORKER_TIMING","action":"ReportEngine_AppendJson","sequence":4,"at":"2027-01-01T00:01:00Z","elapsedMs":50}
{"event":"TICK_TIMING","cycle":1,"chunks":1,"browserMs":55000}
'@ | Set-Content -LiteralPath $j -Encoding UTF8
 $m=(& "$PSScriptRoot/../Measure-Handoff.ps1" $j)|ConvertFrom-Json
 if($m.cycles[0].betweenCallsMs -ne 3975 -or $m.cycles[0].workerMs -ne 95 -or $m.cycles[0].returnCalls -ne 1){throw 'Timing separation failed'}
 'PASS standalone, order, duplicate, missing, truncation, characters, padding, input hash, length, range, partial batch and journal separation'
}finally{Remove-Item -LiteralPath $dir -Recurse -Force}


