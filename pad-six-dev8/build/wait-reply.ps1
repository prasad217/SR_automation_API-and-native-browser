# Read-only slow path. Never reissue a command, return the data or mutate the mailbox.
$ErrorActionPreference='Stop'
$box=@'
%Mailbox%
'@
function Wait-SRReply {
 $reply=Join-Path $box 'reply'
 $ready=Join-Path $box 'ready'
 $clock=[Diagnostics.Stopwatch]::StartNew()
 $lastReadable=0L
 $lastLive=0L
 $nextCheck=0L
 while($clock.Elapsed.TotalMinutes -lt 30){
  try{
   # Allow the worker's same-volume File.Replace to finish during our read.
   $stream=[IO.File]::Open($reply,[IO.FileMode]::Open,[IO.FileAccess]::Read,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
   try{
    $reader=[IO.StreamReader]::new($stream,[Text.Encoding]::UTF8,$true)
    try{$head=$reader.Read()}finally{$reader.Dispose()}
   }finally{$stream.Dispose()}
   if($head -eq 123){return 'READY'} # complete JSON object published atomically
   if($head -ne 87){return 'INVALID_REPLY'} # WAIT
   $lastReadable=$clock.ElapsedMilliseconds
  }catch [IO.IOException]{
   if($clock.ElapsedMilliseconds-$lastReadable -ge 6000){return 'REPLY_UNREADABLE'}
   Start-Sleep -Milliseconds 150
   continue
  }
  if($clock.ElapsedMilliseconds -ge $nextCheck){
   $nextCheck=$clock.ElapsedMilliseconds+500
   try{
    $workerId=[int][IO.File]::ReadAllText($ready)
    $worker=[Diagnostics.Process]::GetProcessById($workerId)
    try{if(!$worker.HasExited){$lastLive=$clock.ElapsedMilliseconds}}finally{$worker.Dispose()}
   }catch{}
   # A final response can arrive just before process exit. Check again after a grace period.
   if($clock.ElapsedMilliseconds-$lastLive -ge 2500){return 'WORKER_UNAVAILABLE'}
  }
  Start-Sleep -Milliseconds 150
 }
 return 'WORKER_TIMEOUT'
}
try{$status=Wait-SRReply}catch{$status='WORKER_CHECK_FAILED'}
@{status=$status}|ConvertTo-Json -Compress
