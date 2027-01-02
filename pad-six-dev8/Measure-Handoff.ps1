# Optional offline diagnostic for a single DEV7/8/8.1 journal. Does not write or print payloads.
param([Parameter(Mandatory=$true)][string]$Journal)
$ErrorActionPreference='Stop'
$path=(Get-Item -LiteralPath $Journal).FullName
$rows=@{}
$cycle=0
$unreadable=0
$previous=$null
$sequence=0
$gaps=0
foreach($line in [IO.File]::ReadLines($path)){
 if(!$line.Trim()){continue}
 try{$e=$line|ConvertFrom-Json -ErrorAction Stop}catch{$unreadable++;continue}
 if($e.event -eq 'FRAME_TIMING'){
  $cycle=[int]$e.cycle
  if($rows.ContainsKey($cycle)){throw 'Repeated cycle number. Select one continuous session.'}
  $rows[$cycle]=[ordered]@{cycle=$cycle;prepareMs=$e.elapsedMs;uploadChunks=$e.chunks;uploadCalls=0;returnChunks=$null;returnCalls=0;workerMs=0;betweenCallsMs=0;browserMs=$null;handoffEstimateMs=$null}
  $previous=$null
 }
 if(!$rows.ContainsKey($cycle)){continue}
 $r=$rows[$cycle]
 if($e.event -eq 'TICK_TIMING'){
  $r.returnChunks=$e.chunks;$r.browserMs=$e.browserMs;$r.handoffEstimateMs=$e.bridgeMs
  $previous=$null
 }
 if($e.event -ne 'WORKER_TIMING'){continue}
 $seq=[int]$e.sequence
 if($sequence -and $seq -ne ($sequence+1)){$gaps++;$previous=$null}
 $sequence=$seq
 if($e.action -eq 'LibraryLookupEngine_UploadJson'){$r.uploadCalls++}
 elseif($e.action -eq 'ReportEngine_AppendJson'){$r.returnCalls++}
 else{$previous=$null;continue}
 $r.workerMs+=[long]$e.elapsedMs
 try{
  $at=if($e.at -is [datetime]){$e.at.ToUniversalTime()}else{[datetimeoffset]::Parse($e.at).UtcDateTime}
  if($previous -and $previous.action -eq $e.action){
   $idle=($at-$previous.at).TotalMilliseconds-[long]$e.elapsedMs
   $r.betweenCallsMs+=[math]::Max(0L,[long]$idle)
  }
  $previous=@{at=$at;action=$e.action}
 }catch{$unreadable++;$previous=$null}
}
if(!$rows.Count){throw 'No FRAME_TIMING entries. Use a run journal.jsonl file.'}
[ordered]@{cycles=@($rows.Keys|Sort-Object|ForEach-Object{$rows[$_]});unreadableLines=$unreadable;workerSequenceBreaks=$gaps}|ConvertTo-Json -Depth 4
