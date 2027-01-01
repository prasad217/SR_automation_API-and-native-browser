param([string]$padRunFolder,[string]$padFrameB64,[string]$Resident)
$ErrorActionPreference='Stop'
try{
$dir=$padRunFolder
$dir=[IO.Path]::GetFullPath($dir)
if(!(Test-Path -LiteralPath $dir -PathType Container)){throw 'Run directory missing.'}
$runtime=Join-Path $env:LOCALAPPDATA 'SR_Universal\Runtime\v1.5.1-dev7'
function Get-SRVerifiedFile([string]$Name,[string]$Expected){
 $p=Join-Path $runtime $Name
 if(!(Test-Path -LiteralPath $p -PathType Leaf)){throw ('Missing runtime file: '+$Name)}
 if((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant() -ne $Expected){throw ('Runtime SHA-256 differs: '+$Name)}
 return $p
}
. (Get-SRVerifiedFile 'windows.ps1' '461894e92a105d5dfb13659f65139680383d6bda8855f5b30ccb9367db41e08e')
function Read-Checkpoint {
 $p=Join-Path $dir 'checkpoint.json'
 $f=Read-SRHead $p
 if($f.version -ne '1.5.1-dev7' -or !$f.runId -or [IO.Path]::GetFullPath([string]$f.runDir) -ine $dir){throw 'Run checkpoint identity differs.'}
 return $f
}
function Set-Progress([string]$Stage,[string]$Detail){
 Write-SRAtomic (Join-Path $dir 'progress.json') (ConvertTo-Json -InputObject @{stage=$Stage;detail=$Detail;updatedAt=[DateTime]::UtcNow.ToString('o')} -Compress)
}
if($Resident){
 if($Resident -cnotmatch '^[a-f0-9]{32}$'){throw 'Invalid worker ID'}
 $folder=Join-Path $dir ('worker-'+$Resident)
 $owner=Join-Path $dir 'current-worker'
 $files=@{
  'LibraryLookupEngine_LibraryPacketJson'=@(1,'cb21b8251ada9ec44f2c909eb89a19ac86182c75313c4cc32a5fbef6d4ed1e48')
  'LibraryLookupEngine_UploadJson'=@(4,'9cb389334ad39359ccd8950847d082e4a2befa3e247034c2f8e0e1138acc328e')
  'ReportEngine_AppendJson'=@(5,'e4316be45faf67838688c7ff79325b627dba483876c6c42529eb398c95ccb0f6')
  'DispatchRequest_DispatchPacketJson'=@(0,'58cd2881bc4f4a842f87f1d70186ec6befaad30b0c65621d04301b2f58c9f0bb')
  'DispatchRequest_AppendJson'=@(5,'cc2a4f61d973e4fd3426b78599463d9464b615484d98af210a9bf9dd6ae1af58')
  'DispatchRequest_ControlJson'=@(7,'586b075643805c13bc21b4761e82b7ccd5f2703693b262c6eb75a49ce87abd91')
  'ReportEngine_ControlJson'=@(8,'b79c8a446fa74041758c770a5355bd68ab14e2f4d4f3cc7708e60e9b3327bc5e')
 }
 foreach($tag in $files.Keys){$null=Get-SRVerifiedFile ($tag+'.ps1') $files[$tag][1]}
 $stop=Join-Path $folder 'stop'
 $reply=Join-Path $folder 'reply'
 $n=0
 Write-SRAtomic (Join-Path $folder 'ready') ([string]$PID)
 while($true){
  $n++
  $inbox=Join-Path $folder 'inbox'
  $wait=[Diagnostics.Stopwatch]::StartNew()
  do{
   if($wait.Elapsed.TotalMinutes -ge 15 -or [IO.File]::Exists($stop)){return}
   $msg=''
   if([IO.File]::Exists($inbox)){try{$msg=[IO.File]::ReadAllText($inbox)}catch{}}
   if($msg.EndsWith('|END')){break}
   Start-Sleep -Milliseconds 40
  }while($true)
  if([IO.File]::ReadAllText($owner) -cne $Resident){throw 'Worker replaced'}
  for($i=0;$i -lt 20;$i++){try{[IO.File]::Delete($inbox);break}catch{if($i -eq 19){throw};Start-Sleep -Milliseconds 40}}
  $pieces=$msg.Split('|')
  $tag=$pieces[0]
  $clock=[Diagnostics.Stopwatch]::StartNew()
  try{
   if($msg.Length -gt 16777216 -or !$files.ContainsKey($tag) -or $pieces.Length -ne (2+$files[$tag][0])){throw 'Invalid local operation'}
   $scriptFile=Get-SRVerifiedFile ($tag+'.ps1') $files[$tag][1]
   $params=@($dir)
   if($pieces.Length -gt 2){$params+=$pieces[1..($pieces.Length-2)]}
   $answer=& $scriptFile @params
   if($answer -isnot [string]){throw 'Unexpected local response'}
   $state=($answer|ConvertFrom-Json).status
  }catch{$state='ERROR';$answer=@{status='ERROR';message='Local worker failed. Inspect the checkpoint before resuming.'}|ConvertTo-Json -Compress}
  try{Add-SRJournal $dir @{event='WORKER_TIMING';at=[datetime]::UtcNow.ToString('o');action=$tag;sequence=$n;elapsedMs=$clock.ElapsedMilliseconds}}catch{}
  for($i=0;$i -lt 20;$i++){try{Write-SRAtomic $reply $answer;break}catch{if($i -eq 19){throw};Start-Sleep -Milliseconds 40}}
  if($state -in @('ERROR','COMPLETE','CANCELLED','HALTED') -or $state -match '^(ANALYSIS ONLY|CHECK WORKBOOK|NO WRITES|FINISHED /)'){return}
 }
}

$fresh=ConvertFrom-SRB64 $padFrameB64
$disk=Read-Checkpoint
if($fresh.runId -cne $disk.runId -or $fresh.contextHash -cne $disk.contextHash -or $fresh.cursor -ne $disk.cursor -or [IO.Path]::GetFullPath([string]$fresh.runDir) -ine $dir -or $fresh.phase -ne $disk.phase){throw 'Bootstrap checkpoint differs. Stop and resume the correct checkpoint.'}
if($fresh.phase -eq 'EXECUTE'){Enter-SRTenantLock $fresh}
Save-SRCheckpoint $fresh
$mailbox=''
Write-SRAtomic (Join-Path $dir 'current-worker') 'standalone'
if(($env:OS -eq 'Windows_NT' -or $env:SR_TEST_WORKER -eq '1') -and $env:SR_DISABLE_WORKER -ne '1'){
 try{
  $session=[guid]::NewGuid().ToString('N')
  $folder=Join-Path $dir ('worker-'+$session)
  [void][IO.Directory]::CreateDirectory($folder)
  Write-SRAtomic (Join-Path $dir 'current-worker') $session
  $options=@{FilePath=(Get-Process -Id $PID).Path;ArgumentList=('-NoLogo -NoProfile -NonInteractive -File "'+$PSCommandPath+'" -padRunFolder "'+$dir+'" -Resident '+$session);PassThru=$true}
  if($env:OS -eq 'Windows_NT'){$options.FilePath=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe';$options.WindowStyle='Hidden'}
  $proc=Microsoft.PowerShell.Management\Start-Process @options
  for($i=0;$i -lt 80;$i++){
   if([IO.File]::Exists((Join-Path $folder 'ready'))){$mailbox=$folder;break}
   if($proc.HasExited){break}
   Start-Sleep -Milliseconds 100
  }
  if(!$mailbox){Write-SRAtomic (Join-Path $folder 'stop') '1'}
 }catch{$mailbox=''}
}
@{status='READY';mailbox=$mailbox}|ConvertTo-Json -Compress
}catch{@{status='ERROR';message=$_.Exception.Message}|ConvertTo-Json -Compress}
