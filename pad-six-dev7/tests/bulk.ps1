$ErrorActionPreference='Stop'
. "$PSScriptRoot/../runtime/windows.ps1"
$env:LOCALAPPDATA=Join-Path ([IO.Path]::GetTempPath()) ('api4-bulk-'+[guid]::NewGuid().ToString('N'))
$company=@{id='tenant1';name='Synthetic DEV'}
$cred=@{mode='key';secret='synthetic';expires=[datetime]::UtcNow.AddHours(1)}
$script:count=0;$script:reads=0;$script:writes=0;$script:maxWave=0;$script:companyId=$company.id
$script:db=@{departments=@();'job-properties'=@();values=@{};'hiring-processes'=@(@{id='proc';name='Standard';active=$true;subStatuses=@{NEW=@('Pending')}})}
$script:failure=0;$script:failureAfterSave=$false;$script:mutateParentAfterSave=$false;$script:failLabel=''
function Check($ok,$msg){if(!$ok){throw $msg};$script:count++}
function Reject($action,$code){$msg='';try{& $action|Out-Null}catch{$msg=$_.Exception.Message};Check ($msg -eq $code) "Expected $code got $msg"}
function Invoke-SRPublicRequest($Credential,$Method,$Path,$Body){
 if($Method -ne 'GET'){throw 'UNEXPECTED_WRITE'}
 $script:reads++
 if($Path -eq '/configuration/company'){return @{status=200;body=@{identifier=$script:companyId;name='Synthetic DEV'}}}
 $a=$Path.Split('?')[0].Split('/');$resource=$a[2]
 if($a.Count -ge 5 -and $a[4] -eq 'values'){$all=@($script:db.values[$a[3]]|Where-Object{$_});return @{status=200;body=@{totalFound=$all.Count;content=$all}}}
 $all=@($script:db[$resource])
 if($a.Count -eq 4){return @{status=200;body=($all|Where-Object id -eq $a[3])}}
 return @{status=200;body=@{totalFound=$all.Count;content=$all}}
}
function Invoke-SRBulkTransport($Credential,$Reviews,[int]$Workers){
 $script:maxWave=[Math]::Max($script:maxWave,@($Reviews).Count)
 $persisted=Read-BulkState $company
 foreach($r in $Reviews){
  if(!@($persisted.steps|Where-Object{$_.state -eq 'UNCERTAIN' -and $_.sentReview.path -eq $r.path -and $_.sentReview.method -eq $r.method}).Count){throw 'NO_DURABLE_INTENT'}
  $script:writes++
  if($script:failure -and !$script:failureAfterSave -and (!$script:failLabel -or $r.label -eq $script:failLabel)){@{status=$script:failure;id='';retryAfter=$script:retryAfter};continue}
  $a=$r.path.Split('/');$resource=$a[2];$id='r'+$script:writes
  if($resource -eq 'job-properties' -and $a.Count -ge 5 -and $a[4] -eq 'values'){
    $parent=$a[3];$p=$script:db['job-properties']|Where-Object id -eq $parent
    if(!$p.active){throw 'VALUE_BEFORE_ACTIVATION'}
    if($r.method -eq 'POST'){$item=@{id=$id;label=$r.body.label};$script:db.values[$parent]=@($script:db.values[$parent]|Where-Object{$_})+@($item)}
    else{$item=$script:db.values[$parent]|Where-Object id -eq $a[5];$item.label=$r.body[0].value;$id=$item.id}
  }elseif($r.method -eq 'POST'){
    $item=@{id=$id;label=$r.body.label}
    if($resource -eq 'job-properties'){$item.category=$r.body.category;$item.visible=$r.body.visible;$item.active=$false}
    $script:db[$resource]+=$item
  }else{
    $item=$script:db[$resource]|Where-Object id -eq $a[3];$id=$item.id
    if($r.method -eq 'PUT'){$item.active=$true}else{$item.label=$r.body[0].value}
  }
  if($script:mutateParentAfterSave -and $resource -eq 'job-properties' -and $a.Count -ge 5 -and $a[4] -eq 'values'){$p.visible=!$p.visible}
  if($script:failure -and (!$script:failLabel -or $r.label -eq $script:failLabel)){@{status=$script:failure;id=''}}else{@{status=if($r.method -eq 'POST'){201}else{200};id=$id}}
 }
}
function Row($n,$kind,$mode,$label='',$parent='',$reference='',$category='job',$visible='yes'){
 @{row=$n;sheet='API Bulk';kind=$kind;mode=$mode;label=$label;parent=$parent;reference=$reference;category=$category;visible=$visible}
}
function Finish($p){
 for($i=0;$i -lt 500 -and $p.status -eq 'APPROVED';$i++){$p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner}
 return $p
}
try{
 $sheet=@{sheet='API Bulk';rows=@(@{row=1;cells=@{A='Module';B='Operation';C='Label';D='Parent';E='Category';F='Visible'}},@{row=2;cells=@{A='Job Field';B='Create';C='Brand';E='job';F='Yes'}})}
 $parsed=@(Get-BulkWorkbookRows $sheet 1)
 Check ($parsed.Count -eq 1 -and $parsed[0].label -eq 'Brand') 'Workbook headers'
 Reject {Get-BulkWorkbookRows $sheet 3} HEADER
 $items=@((Row 2 values Create A Brand),(Row 3 departments Create Finance),(Row 4 fields Create Brand),(Row 5 values Create B Brand),(Row 6 departments Create Sales))
 $p=New-BulkPlan $cred $company $items
 Check ($script:writes -eq 0) 'Preview wrote'
 Check (@($p.steps|Where-Object state -eq 'INVALID').Count -eq 0) 'Unexpected invalid'
 Check (@($p.steps|Where-Object generated).Count -eq 1) 'Generated activation once'
 Check (@($p.steps|Where-Object {$_.request.kind -eq 'values' -and $_.dependsOn}).Count -eq 2) 'Dependencies'
 Check ($script:reads -le 4) 'Planning repeated inventory too many times'
 $p=Start-BulkRun $cred $company $p 3
 Check ($p.status -eq 'APPROVED' -and $script:writes -eq 0) 'Approval wrote'
 Reject {Start-BulkRun $cred $company (New-BulkPlan $cred $company @((Row 7 departments Create Marketing))) 1} HOLD
 $snap=@{}
 $duplicates=@(@{label='Sales'},@{label=' SALES '})
 Check (@(Find-ConfigLabel $duplicates 'one' 'Sales' $snap).Count -eq 2) 'Index retains collisions'
 Check (@(Find-ConfigLabel @() 'two' 'Sales' $snap).Count -eq 0) 'Index separates paths'
 $p=Finish $p
 Check ($p.status -eq 'COMPLETE') ('Batch stopped '+(ConvertTo-Json $p -Depth 10 -Compress))
 Check (@($p.steps|Where-Object state -eq 'VERIFIED').Count -eq 6) 'Six verified steps'
 Check ($script:writes -eq 6 -and $script:maxWave -eq 3) 'Wave bound'
 Check ($script:db['job-properties'][0].active -and @($script:db.values[$script:db['job-properties'][0].id]).Count -eq 2) 'Parent and values'
 $p=New-BulkPlan $cred $company @((Row 2 departments Create Finance),(Row 3 fields Update BrandNew '' Brand),(Row 4 values Update Alpha Brand A))
 Check (@($p.steps|Where-Object state -eq 'SKIPPED_EXISTING').Count -eq 1) 'Existing skipped'
 $p=Finish (Start-BulkRun $cred $company $p 2)
 Check ($p.status -eq 'COMPLETE' -and $script:db['job-properties'][0].label -eq 'BrandNew') 'Field rename'
 Check ($script:db.values[$script:db['job-properties'][0].id][0].label -eq 'Alpha') 'Value rename using verified parent ID'
 $p=New-BulkPlan $cred $company @((Row 2 departments Create Dup),(Row 3 departments Create dup))
 Check (@($p.steps|Where-Object state -eq 'INVALID').Count -eq 2) 'Duplicate source input'
 Reject {Start-BulkRun $cred $company $p 1} VALIDATION
 $p=New-BulkPlan $cred $company @((Row 2 values Create Unbound Missing))
 Check ($p.steps[0].state -eq 'INVALID') 'Unknown parent'
 $p=New-BulkPlan $cred $company @((Row 2 fields Create X '' '' job ''))
 Check ($p.steps[0].code -eq 'VISIBLE_REQUIRED') 'Visibility mandatory'
 $script:companyId='other';Reject {New-BulkPlan $cred $company $items} TENANT;$script:companyId=$company.id
 # Approval is persisted; a later inventory drift must stop without sending.
 $p=Start-BulkRun $cred $company (New-BulkPlan $cred $company @((Row 2 departments Create Drift))) 1
 $script:db.departments+=@{id='external';label='Drift'}
 $before=$script:writes;$p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner
 Check ($p.status -eq 'STOPPED' -and $script:writes -eq $before) 'Drift stops before write'
 $p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner -Cancel
 Check ($p.status -eq 'CANCELLED') 'Cancel stopped'
 # Failure after actual save: checkpoint holds; resume must read back, never resend.
 $p=Start-BulkRun $cred $company (New-BulkPlan $cred $company @((Row 2 departments Create Recovery),(Row 3 departments Create Later))) 1
 $script:failure=500;$script:failureAfterSave=$true
 $before=$script:writes;$p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner
 Check ($p.status -eq 'HOLD' -and $script:writes -eq $before+1) 'Uncertain holds'
 $p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner
 Check ($script:writes -eq $before+1) 'Never replay uncertain'
 Reject {Invoke-BulkStep $cred $company $p.id -Owner $p.owner -Cancel} HOLD
 $script:failure=0;$script:failureAfterSave=$false;$script:mutateParentAfterSave=$false;$script:failLabel=''
 $p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner -Reconcile
 Check ($p.status -eq 'APPROVED' -and $p.steps[0].state -eq 'RECONCILED_STATE' -and $script:writes -eq $before+1) 'Reconcile no write'
 $p=Finish $p;Check ($p.status -eq 'COMPLETE' -and $script:writes -eq $before+2) 'Resume only unsent'
 # A definitive rate-limit rejection stops all future waves; no automatic write retry.
 $p=Start-BulkRun $cred $company (New-BulkPlan $cred $company @((Row 2 departments Create RateLimited),(Row 3 departments Create AfterRate))) 1
 $script:retryAfter=60;$script:failure=429;$before=$script:writes
 $p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner
 Check ($p.status -eq 'STOPPED' -and $p.steps[0].code -eq 'RATE_LIMIT') 'Rate limit stopped'
 $p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner;Check ($script:writes -eq $before+1) 'No rate-limit replay'
 $script:failure=0;$p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner -Cancel
 Check ($p.steps[1].state -eq 'CANCELLED') 'Cancel unsent record'
 Check ($p.steps[0].retryUtc -and (ConvertTo-SRUtc $p.steps[0].retryUtc) -gt [datetime]::UtcNow) 'No Retry-After on rejected row'
 $retry=New-BulkPlan $cred $company @((Row 2 departments Create AfterRate))
 Reject {Start-BulkRun $cred $company $retry 1} RATE_LIMIT
 Reject {Invoke-ConfigDecision $cred $company $null} RATE_LIMIT
 Assert-ConfigCooldown @{id='other'}
 $script:retryAfter=0
 Write-SRAtomic (Join-Path (Get-BulkRoot) ($company.id+'.cooldown.txt')) ([datetime]::UtcNow.AddMinutes(-1).ToString('o'))
 Assert-ConfigCooldown $company
 # API4.2: existing-field conflicts and exact parent dependency contracts.
 $field=$script:db['job-properties'][0]
 $before=$script:writes
 $p=New-BulkPlan $cred $company @((Row 2 fields Create BrandNew '' '' organization yes),(Row 3 values Create WrongParent BrandNew))
 Check (@($p.steps|Where-Object code -eq 'FIELD_CONFLICT').Count -eq 1) 'Wrong-category duplicate must be invalid'
 Reject {Start-BulkRun $cred $company $p 1} VALIDATION
 $p=New-BulkPlan $cred $company @((Row 2 fields Create BrandNew '' '' job no),(Row 3 values Create WrongParent BrandNew))
 Check (@($p.steps|Where-Object code -eq 'FIELD_CONFLICT').Count -eq 1) 'Wrong-visibility duplicate must be invalid'
 Reject {Start-BulkRun $cred $company $p 1} VALIDATION
 $p=New-BulkPlan $cred $company @((Row 2 fields Create BrandNew '' '' wrong yes))
 Check ($p.steps[0].code -eq 'VALIDATION') 'Invalid category not skipped'
 $p=New-BulkPlan $cred $company @((Row 2 fields Create BrandNew),(Row 3 values Create ParentDrift BrandNew))
 Check ($p.steps[0].code -eq 'EXISTING_COMPATIBLE') 'Exact existing field reuse'
 $p=Start-BulkRun $cred $company $p 1
 $field.category='organization'
 $p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner
 Check ($p.status -eq 'STOPPED' -and $p.steps[1].code -eq 'PARENT_DRIFT' -and $script:writes -eq $before) 'Changed parent blocks write'
 $field.category='job'
 $p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner -Cancel
 $field.archived=$true
 $p=New-BulkPlan $cred $company @((Row 2 values Create ArchivedParent BrandNew))
 Check ($p.steps[0].code -eq 'FIELD_CONFLICT') 'Archived parent blocks'
 $field.Remove('archived')
 $p=Start-BulkRun $cred $company (New-BulkPlan $cred $company @((Row 2 fields Create NewParent),(Row 3 values Create Child NewParent))) 1
 Check ($p.steps[0].request.kind -eq 'fields' -and $p.steps[1].generated -and $p.steps[2].request.kind -eq 'values') 'Preview phase order'
 $p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner
 $newField=$script:db['job-properties']|Where-Object label -eq 'NewParent'
 $newField.visible=$false
 $before=$script:writes
 $p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner
 Check ($p.status -eq 'STOPPED' -and $p.steps[1].code -eq 'PARENT_DRIFT' -and $script:writes -eq $before) 'New parent drift blocks activation'
 $p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner -Cancel
 # State changes, corrupt plan, and old active checkpoint cannot be dispatched.
 $p=Start-BulkRun $cred $company (New-BulkPlan $cred $company @((Row 2 departments Create Fingerprint))) 1
 $before=$script:writes
 Reject {Invoke-BulkStep $cred $company $p.id} STALE_OWNER
 $path=Get-BulkPath $company
 $original=Get-Content $path -Raw
 Write-SRAtomic $path ($original.Replace('"Fingerprint"','"Changed"'))
 Reject {Invoke-BulkStep $cred $company $p.id -Owner $p.owner} CHECKPOINT_DRIFT
 Write-SRAtomic $path ($original.Replace('"PENDING"','"VERIFIED"'))
 Reject {Invoke-BulkStep $cred $company $p.id -Owner $p.owner} CHECKPOINT_DRIFT
 # A rewritten state checksum alone cannot authorize a modified approved plan on resume.
 $modified=ConvertFrom-Json -InputObject $original
 $modified.steps[0].request.label='Unauthorized change'
 Save-BulkState $company $modified
 Reject {Resume-BulkOwner $cred $company $p.id} CHECKPOINT_DRIFT
 Write-SRAtomic $path ($original.Replace('API4-BULK-3','API4-BULK-1'))
 Reject {Resume-BulkOwner $cred $company $p.id} CHECKPOINT_VERSION
 Write-SRAtomic $path $original
 Check ($script:writes -eq $before) 'No write on invalid checkpoint'
 $p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner -Cancel
 # Additional negative cases: company changes after approval, readback drift, mixed transport wave.
 $p=Start-BulkRun $cred $company (New-BulkPlan $cred $company @((Row 2 departments Create CompanyDrift))) 1
 $before=$script:writes;$script:companyId='different'
 Reject {Invoke-BulkStep $cred $company $p.id -Owner $p.owner} TENANT
 Check ($before -eq $script:writes) 'Foreign company must never get a write'
 $script:companyId=$company.id;$p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner -Cancel
 $p=Start-BulkRun $cred $company (New-BulkPlan $cred $company @((Row 2 values Create ChangedAfterSend BrandNew))) 1
 $before=$script:writes;$script:mutateParentAfterSave=$true
 $p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner
 Check ($p.status -eq 'HOLD' -and $p.steps[0].state -eq 'UNCERTAIN' -and $script:writes -eq $before+1) 'Parent change after send must remain uncertain'
 $script:mutateParentAfterSave=$false;$field.visible=$true
 $p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner -Reconcile
 Check ($p.status -eq 'COMPLETE' -and $p.steps[0].state -eq 'RECONCILED_STATE' -and $script:writes -eq $before+1) 'Parent restored; reconcile without resend'
 $p=Start-BulkRun $cred $company (New-BulkPlan $cred $company @((Row 2 departments Create GoodA),(Row 3 departments Create PartialReject),(Row 4 departments Create GoodB),(Row 5 departments Create DoNotSend))) 3
 $script:failure=429;$script:failLabel='PartialReject';$before=$script:writes
 $p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner
 Check ($p.status -eq 'STOPPED' -and @($p.steps|Where-Object state -eq 'VERIFIED').Count -eq 2 -and @($p.steps|Where-Object state -eq 'REJECTED').Count -eq 1 -and $script:writes -eq $before+3) 'Mixed wave preserves successful receipts and stops'
 $p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner
 Check ($script:writes -eq $before+3) 'No next wave after mixed rejection'
 $script:failure=0;$script:failLabel='';$p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner -Cancel
 Check (@($p.steps|Where-Object state -eq 'CANCELLED').Count -eq 1) 'Only unsent row cancelled'
 # 1,000 synthetic rows: preview only, cached reads. No live writes.
 $many=@(for($i=1;$i -le 1000;$i++){Row ($i+1) departments Create ('Mock '+$i)})
 $beforeReads=$script:reads;$before=$script:writes;$sw=[Diagnostics.Stopwatch]::StartNew()
 $p=New-BulkPlan $cred $company $many;$sw.Stop()
 Check ($p.steps.Count -eq 1000 -and !@($p.steps|Where-Object state -ne 'PENDING').Count) '1,000 preview records'
 Check ($script:reads-$beforeReads -eq 2 -and $script:writes -eq $before) '1,000 preview: one identity and one inventory read, no writes'
 "1000-row mock preview: $($sw.ElapsedMilliseconds) ms; 2 GETs; 0 writes"
 # 30 actual durable mock sends, independent waves.
 $p=Start-BulkRun $cred $company (New-BulkPlan $cred $company @($many|Select-Object -First 30)) 3
 $before=$script:writes;$p=Finish $p
 Check ($p.status -eq 'COMPLETE' -and $script:writes-$before -eq 30) '30-record durable batch'
 $p=Start-BulkRun $cred $company (New-BulkPlan $cred $company @((Row 1 departments Create LeaseA),(Row 2 departments Create LeaseB))) 1
 $old=Resume-BulkOwner $cred $company $p.id
 $new=Resume-BulkOwner $cred $company $p.id
 $before=$script:writes
 Reject {Invoke-BulkStep $cred $company $p.id -Owner $old.owner} STALE_OWNER
 Check ($before -eq $script:writes) 'Superseded session sent a write'
 $wave=$null
 $p=Invoke-BulkStep $cred $company $p.id -Owner $new.owner -Delta ([ref]$wave)
 Check ($wave.Count -eq 1 -and $wave[0].state -eq 'VERIFIED') 'Delta contains exactly one verified change'
 $p=Invoke-BulkStep $cred $company $p.id -Owner $new.owner
 Check ($p.status -eq 'COMPLETE') 'New owner can finish'
 if($env:SR_BULK_STRESS -eq '1'){
  $stress=@(for($i=1;$i -le 1000;$i++){Row ($i+1) departments Create ('Stress '+$i)})
  $p=Start-BulkRun $cred $company (New-BulkPlan $cred $company $stress) 3
  $before=$script:writes;$sw=[Diagnostics.Stopwatch]::StartNew()
  $p=Finish $p;$sw.Stop()
  Check ($p.status -eq 'COMPLETE' -and $script:writes-$before -eq 1000 -and @($p.steps|Where-Object state -eq 'VERIFIED').Count -eq 1000) '1000 durable mock writes'
  "1000-record durable synthetic batch: $($sw.Elapsed.TotalSeconds.ToString('F2')) seconds; 1000 verified; max wave 3"
 }
 "$script:count bulk checks passed"
}finally{if(Test-Path -LiteralPath $env:LOCALAPPDATA){Remove-Item -LiteralPath $env:LOCALAPPDATA -Recurse -Force}}
