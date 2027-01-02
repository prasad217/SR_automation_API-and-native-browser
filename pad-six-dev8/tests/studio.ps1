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
  if($script:simulateLostResponse){throw "TRANSPORT_INTERRUPTED"}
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
$env:SR_TEST_WORKER='1'
function Read-SRPublicCredential($Frame){return $script:cred}
function Confirm-StudioPlan($message){$script:approvals++;return $script:approve}
$template=Get-Content "$PSScriptRoot/../runtime/dashboard.html" -Raw
function Trial($mode,[bool]$yes,[bool]$mixed,$kinds){
 $script:approvals=0;$script:approve=$yes
 $dir=Join-Path $env:LOCALAPPDATA ([guid]::NewGuid().ToString('N'));[void][io.directory]::CreateDirectory($dir)
 $path=Join-Path $dir 'input-sample.xlsx'
 Copy-Item "$PSScriptRoot/../samples/Unified_DEV8.xlsx" $path
 $h=(Get-FileHash $path).Hash
 $mods=@($kinds);if($mixed){$mods+='screening_questions'}
 $j=@{modules=$mods;mode=$mode;action='start';apiConfirm=$true;apiCompany='tenant1';tenant='tenant1';browserConfirm=$mixed}
 Check (Test-SRWorkbookSelection $j) 'selection'
 $s=Convert-SRHybridSettings $j $company;$s.policy.studioHash=$h
 Check ($s.internalApproved -eq $mixed) 'route'
 $f=@{version='1.5.1-dev8.1';runId=(Split-Path $dir -Leaf);runDir=$dir;settings=$s;phase='DISCOVER';deferredWorkbook=@{name='input-sample.xlsx';sha=$h};trace=@();cursor=0;reconcile=$false;approvedFingerprint='';startedAt=[datetime]::UtcNow.ToString('o')}
 Save-SRCheckpoint $f
 $f=Read-SRHead (Join-Path $dir 'checkpoint.json')
 Complete-SRWorkbookPreflight $f
 $f=Expand-SRContext (Read-SRHead (Join-Path $dir 'checkpoint.json'))
 $p=@{preflightOnly=!$mixed;workbookFingerprint=$f.workbook.fingerprint;workbookName='sample.xlsx';ops=@();issues=@();moduleChecks=@()}
 if($mixed){
   $p.fingerprint='mock-approved';$p.ops=@(@{module='screening_questions';key='native1';operation='CREATE';status='READY';name='Test';object=@{source=@{row=2;sheet='Screening Questions'}}})
 }
 $f.phase='APPROVAL';Set-SRProperty $f 'plan' ($p|ConvertTo-Json -Depth 50|ConvertFrom-Json)
 $response=Invoke-SRProcessTick '' $template @{kind='APPROVAL';frame=$f}
 $r=Get-Content (Join-Path $dir 'report.json') -Raw|ConvertFrom-Json
 Write-Host $mode $response.status $script:approvals $script:writes ($r.records.status -join ',')
 return @{r=$r;res=$response;frame=$f}
}
try{
 $list=@('departments','fields','values','processes')
 $x=Trial Analyze $false $false $list
 Check (!$script:approvals -and !$script:writes -and $x.r.records.Count -eq 5) 'analysis'
 $x=Trial Create $false $true $list
 Check ($script:approvals -eq 1 -and !$script:writes -and $x.r.records.Count -eq 6 -and @($x.r.records|Where-Object status -eq PENDING).Count -eq 0) 'decline'
 $x=Trial Create $true $true $list
 Check ($script:approvals -eq 1 -and $script:writes -eq 4 -and $x.res.status -ceq 'CONTINUE' -and $x.frame.phase -eq 'EXECUTE') 'mixed'
 Check (@($x.r.records|Where-Object status -eq 'CREATED_VERIFIED').Count -eq 3) 'readback'
 Exit-SRTenantLock $x.frame
 $script:db.departments=@()
 $x=Trial Create $true $false @('departments','applications')
 Check ($script:writes -eq 5 -and $x.res.status -like 'FINISHED*' -and $x.r.records.Count -eq 2) 'api only'
 $x=Trial Update $true $false @('departments')
 Check (!$script:approvals -and $x.r.records[0].status -eq 'REVIEW_REQUIRED') 'unsupported'
 $script:failure=503;$script:db.departments=@()
 $x=Trial Create $true $true @('departments')
 Check ($x.res.status -like 'HALTED*' -and @($x.r.records|Where-Object status -eq 'WRITE_UNCONFIRMED').Count -eq 1 -and $x.frame.phase -ne 'EXECUTE') 'uncertain API result must stop native dispatch'
 Check (@($x.r.records|Where-Object status -eq 'CANCELLED').Count -eq 1) 'unsent browser record'
 Check ($script:writes -eq 6) 'no automatic retry'
 $env:LOCALAPPDATA=Join-Path $env:LOCALAPPDATA 'interrupted'
 $script:simulateLostResponse=$true
 $script:db['job-properties']=@();$script:db.values=@{}
 $x=Trial Create $true $true @('departments','fields','values')
 Check ($x.res.status -like 'HALTED*' -and $script:writes -eq 7) 'no retry after transport exception'
 Check (@($x.r.records|Where-Object status -eq 'WRITE_UNCONFIRMED').Count -eq 1) 'durable intent after interruption'
 Check (@($x.r.records|Where-Object status -eq 'CANCELLED').Count -eq 4) 'unsent rows after interruption'
 $env:LOCALAPPDATA=Split-Path $env:LOCALAPPDATA -Parent
 Write-Host 'PASS studio' $script:count
}finally{Remove-Item $env:LOCALAPPDATA -Recurse -Force}
