$ErrorActionPreference='Stop'
. "$PSScriptRoot/../runtime/windows.ps1"
$root=Join-Path ([io.path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
[void][io.directory]::CreateDirectory($root)
try{
 $head=Join-Path $root 'checkpoint.json'
 $f=@{runId='sample1';cursor=2;phase='EXECUTE';runDir=$root;contextFile='fixture';trace=@()}
 Save-SRCheckpoint $f
 if(@((Read-SRHead $head).trace).Count){throw 'Empty trace'}
 $f.trace+=@{nonce='a1';request=@{write=$false};response=@{status=200;body=('abc'*60000)}}
 Save-SRCheckpoint $f
 $chunk=@(Get-ChildItem $root -Filter 'trace-*.json')
 if($chunk.Count -ne 1){throw 'No large trace snapshot'}
 $stamp=$chunk[0].LastWriteTimeUtc
 $f.trace+=@{nonce='a2';request=@{write=$true};response=$null}
 Save-SRCheckpoint $f
 $size=(Get-Item $head).Length
 if($size -gt 1024 -or (Get-Item $chunk[0].FullName).LastWriteTimeUtc -ne $stamp){throw 'Repeated immutable write'}
 $loaded=Read-SRHead $head
 if($loaded.trace.Count -ne 2 -or $loaded.trace[0].response.body.Length -ne 180000 -or !$loaded.trace[1].request.write){throw 'Restore failed'}
 $loaded.trace[1].response=@{status=201;body=@{id=1}}
 Save-SRCheckpoint $loaded
 if((Read-SRHead $head).trace[1].response.status -ne 201){throw 'Lost receipt'}
 [IO.File]::WriteAllText($chunk[0].FullName,'{}')
 $caught=$false
 try{$null=Read-SRHead $head}catch{$caught=$_.Exception.Message -match 'digest mismatch'}
 if(!$caught){throw 'Damaged trace accepted'}
 Remove-Item $chunk[0].FullName
 $caught=$false
 try{$null=Read-SRHead $head}catch{$caught=$true}
 if(!$caught){throw 'Missing trace accepted'}
 foreach($ms in 109,78){Add-SRJournal $root @{event='REQUEST_RECEIPT';tag='targeted:library:Private';elapsedMs=$ms}}
 Add-SRJournal $root @{event='TICK_TIMING';browserMs=280;handlerMs=25;checkpointMs=2}
 $page=[io.file]::ReadAllText((Join-Path $root 'timing.html'))
 if($page -match 'Private' -or !$page.Contains('>187<') -or !$page.Contains('>109<') -or !$page.Contains('>280<')){throw 'Invalid timing totals or private label'}
 Write-Output "PASS segmented checkpoint, pending write, receipt recovery, damaged/missing trace rejection, timing aggregation. Payload 180000 chars. Head $size bytes."
}finally{Remove-Item -Recurse -Force $root}
