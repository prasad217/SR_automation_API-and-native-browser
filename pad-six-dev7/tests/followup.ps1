param($dir,$mode)
$ErrorActionPreference='Stop'
$env:LOCALAPPDATA=$dir
. "$PSScriptRoot/../runtime/windows.ps1"
function Export-Fixture($x,$name){Write-SRAtomic "$dir/$name.json" (ConvertTo-Json -InputObject $x -Depth 100 -Compress)}
if($mode -eq 'init'){
 foreach($n in 'changes','initial'){
  $book=Read-SRWorkbook "$PSScriptRoot/data/$n.xlsx" -SkipDocuments -SelectedModules @('screening_questions','question_sets')
  Export-Fixture $book $n
 }
 Copy-Item "$PSScriptRoot/data/changes.xlsx" "$dir/input-changes.xlsx"
}elseif($mode -eq 'refresh'){
 $original=Get-Content "$dir/first.json" -Raw -Encoding UTF8|ConvertFrom-Json
 $frame=$original.frame
 Save-SRContext $frame;Save-SRCheckpoint $frame
 $report=Get-SRReport $dir $frame
 foreach($out in $original.outcomes){Merge-SROutcome ($report.records|Where-Object {$_.key -ceq $out.key}) $out}
 Export-Fixture $report 'report'
 $disk=Read-SRHead "$dir/checkpoint.json"
 $result=Invoke-SRProcessTick '' '' @{kind='COMPLETE';frame=$disk}
 if($result.status -ne 'CONTINUE'){throw 'Expected a second review'}
 $next=Expand-SRContext (Read-SRHead "$dir/checkpoint.json")
 if($next.followup.targets.Count -ne 4 -or $next.phase -ne 'DISCOVER' -or $next.approvedFingerprint -or $next.cursor){throw 'Second review cannot inherit approval.'}
 if(Start-SRSetReview $next){throw 'Loop detected'}
 Export-Fixture $next 'next'
}elseif($mode -eq 'review'){
 $f=Get-Content "$dir/review.json" -Raw -Encoding UTF8|ConvertFrom-Json
 Assert-SRSetReview $f
 $f.plan.ops[0].baseline.id='changed'
 $failed=$false
 try{Assert-SRSetReview $f}catch{$failed=$true}
 if(!$failed){throw 'Drift accepted'}
}

if($mode -in 'Yes','No','finish'){
 $env:SR_TEST_WORKER='1'
 $template=Get-Content "$PSScriptRoot/../runtime/dashboard.html" -Raw -Encoding UTF8
 if($mode -in 'Yes','No'){
  # Isolate the Windows dialog in memory. Only this synthetic run is processed.
  $review=Get-Content "$dir/review.json" -Raw -Encoding UTF8|ConvertFrom-Json
  if(!$review.followup -or $review.runDir -cne $dir -or $review.plan.ops.Count -ne 4){throw 'Fixture scope'}
  $body=(Get-Command Invoke-SRProcessTick).Definition.Replace('Add-Type -AssemblyName System.Windows.Forms','')
  $body=$body.Replace("[Windows.Forms.MessageBox]::Show(`$message,'Approve actual configuration writes','YesNo','Warning','Button2')",'$script:answer')
  if($body.Contains('[Windows.Forms.MessageBox]')){throw 'Dialog stub missing'}
  $script:answer=$mode
  Set-Item function:Invoke-SRProcessTick ([scriptblock]::Create($body))
  $res=Invoke-SRProcessTick '' $template @{kind='APPROVAL';frame=$review}
  $snapshot=Get-SRReport $dir $review
  if(@($snapshot.records|Where-Object status -eq 'UPDATED_VERIFIED').Count -ne 2){throw 'First results lost'}
  if($mode -eq 'No'){
   if($res.status -ne 'CANCELLED' -or @($snapshot.records|Where-Object status -eq 'CANCELLED').Count -ne 4){throw 'Second review refusal not respected'}
  }else{
   if($res.status -ne 'CONTINUE' -or $review.approvedFingerprint -cne $review.plan.fingerprint -or $review.phase -cne 'EXECUTE'){throw 'Second approval missing'}
   Export-Fixture $review 'approved'
  }
 }else{
  $completed=Get-Content "$dir/completed.json" -Raw -Encoding UTF8|ConvertFrom-Json
  $f=Get-Content "$dir/approved.json" -Raw -Encoding UTF8|ConvertFrom-Json
  foreach($out in $completed.outcomes){
   $r=Invoke-SRProcessTick '' $template @{kind='OUTCOME';frame=$f;outcome=$out}
   if($r.status -ne 'CONTINUE'){throw 'Unexpected stop'}
  }
  $r=Invoke-SRProcessTick '' $template @{kind='COMPLETE';frame=$f}
  if($r.status -notmatch 'UPDATED_VERIFIED 6'){throw "Wrong merged report $($r.status)"}
 }
}
