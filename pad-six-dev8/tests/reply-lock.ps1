# Exercise Windows sharing violations, the retry policy on the published action and its slow path.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$pad=[IO.File]::ReadAllText((Join-Path $root 'pages/RuntimeSetup.txt'))
$matchesRead=[regex]::Matches($pad,'(?m)^ +File\.ReadTextFromFile\.ReadText File: WorkerReply [^\r\n]+\r\n +ON ERROR REPEAT (\d+) TIMES WAIT (\d+)\r\n +END\r\n')
if($matchesRead.Count -ne 2 -or [regex]::Matches($pad,'File.WriteText File: WorkerInput').Count -ne 1){throw 'Unexpected exchange contract'}
$retry=[int]$matchesRead[0].Groups[1].Value
$delay=[int]$matchesRead[0].Groups[2].Value
$inline=Get-Content -LiteralPath (Join-Path $root 'tests/inline.json') -Raw -Encoding UTF8|ConvertFrom-Json
$watch=@($inline|Where-Object {$_.script.StartsWith('# Read-only slow path')})
if($watch.Count -ne 1){throw 'Missing embedded slow path'}
$box=Join-Path ([IO.Path]::GetTempPath()) ("sr lock O'Brien "+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($box)
$reply=Join-Path $box 'reply'
$ready=Join-Path $box 'ready'
$inbox=Join-Path $box 'inbox'
$code=[scriptblock]::Create($watch[0].script.Replace('Sample',$box))
function Assert-Watch($expected){
 $result=(& $code)|ConvertFrom-Json
 if($result.status -ne $expected){throw "Expected $expected got $($result.status)"}
}
function Start-DelayedReply([int]$ms){
 $task=[powershell]::Create()
 [void]$task.AddScript({
  param($file,$ms)
  $held=[IO.File]::Open($file,'Open','ReadWrite','None')
  try{
   [IO.File]::WriteAllText("$file.locked",'1')
   Start-Sleep -Milliseconds $ms
  }finally{$held.Dispose()}
  [IO.File]::WriteAllText("$file.new",'{"status":"READY"}')
  [IO.File]::Replace("$file.new",$file,[System.Management.Automation.Language.NullString]::Value)
 }).AddArgument($reply).AddArgument($ms)
 $handle=$task.BeginInvoke()
 for($i=0;$i -lt 200 -and ![IO.File]::Exists("$reply.locked");$i++){Start-Sleep -Milliseconds 15}
 if(![IO.File]::Exists("$reply.locked")){throw 'No lock acquired'}
 return @{ps=$task;handle=$handle}
}
function Complete-DelayedReply($job){
 try{$job.ps.EndInvoke($job.handle);if($job.ps.HadErrors){throw 'Publisher failed'}}finally{$job.ps.Dispose()}
 [IO.File]::Delete("$reply.locked")
}
try{
 [IO.File]::WriteAllText($ready,[string]$PID)
 [IO.File]::WriteAllText($inbox,'SYNTHETIC|END')
 $stamp=[IO.File]::GetLastWriteTimeUtc($inbox)
 foreach($ms in 350,1450){
  [IO.File]::WriteAllText($reply,'WAIT')
  $job=Start-DelayedReply $ms
  $failures=0
  try{
   for($n=0;$n -le $retry;$n++){
    try{$data=[IO.File]::ReadAllText($reply);break}
    catch [IO.IOException]{
     if(($_.Exception.HResult -band 65535) -ne 32 -or $n -eq $retry){throw}
     $failures++
     Start-Sleep -Seconds $delay
    }
   }
  }finally{Complete-DelayedReply $job}
  if(!$failures -or $data -cne '{"status":"READY"}'){throw 'Did not reproduce and recover'}
  Write-Output "PASS lock $ms ms. Windows error 32 reproduced, $failures failed read(s), complete JSON recovered."
 }
 [IO.File]::WriteAllText($reply,'WAIT')
 $job=Start-DelayedReply 700
 try{Assert-Watch READY}finally{Complete-DelayedReply $job}
 [IO.File]::WriteAllText($ready,'-1')
 Assert-Watch READY
 [IO.File]::WriteAllText($reply,'WAIT')
 Assert-Watch WORKER_UNAVAILABLE
 [IO.File]::WriteAllText($reply,'invalid')
 Assert-Watch INVALID_REPLY
 $held=[IO.File]::Open($reply,'Open','ReadWrite','None')
 try{Assert-Watch REPLY_UNREADABLE}finally{$held.Dispose()}
 if([IO.File]::GetLastWriteTimeUtc($inbox) -ne $stamp -or [IO.File]::ReadAllText($inbox) -cne 'SYNTHETIC|END'){throw 'Command mutated'}
 'PASS embedded watcher, final reply after exit, dead worker, invalid reply, persistent lock. Inbox unchanged.'
}finally{
 foreach($name in 'ready','reply','reply.new','reply.locked','inbox'){[IO.File]::Delete((Join-Path $box $name))}
 [IO.Directory]::Delete($box,$false)
}
