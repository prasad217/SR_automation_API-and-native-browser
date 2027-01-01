$ErrorActionPreference='Stop'
. "$PSScriptRoot/../runtime/windows.ps1"
$env:LOCALAPPDATA=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
$company=@{id='tenant1'}
$script:count=0
function Check($ok,$msg){if(!$ok){throw $msg};$script:count++}
function Reject($action,$code){
    $msg=''
    try{& $action|Out-Null}catch{$msg=$_.Exception.Message}
    Check ($msg -eq $code) "Expected $code got $msg"
}
$script:db=@{departments=@();'job-properties'=@();values=@();'hiring-processes'=@(@{id='proc';name='Standard';active=$true;subStatuses=@{NEW=@('Pending')}})}
$script:writes=0;$script:failure=0;$script:identity='tenant1'
function Invoke-SRPublicHttp($Method,$Path,$Headers,$Body,$ContentType){
 if($Path -eq '/configuration/company'){return @{status=200;body=@{identifier=$script:identity}}}
 $a=$Path.Split('?')[0].Split('/');$k=$a[2]
 if($a[4] -eq 'values'){$k='values'}
 $all=$script:db[$k]
 if($Method -eq 'GET'){
    if($k -eq 'values' -and $script:paginate){
        if($Path -match 'pageId=next' -and $script:paginate -eq 1){return @{status=200;body=@{content=@(@{id='v2';label='B'})}}}
        return @{status=200;body=@{content=@(@{id='v1';label='A'});nextPageId='next'}}
    }
    if($a.Count -eq 4){return @{status=200;body=($all|Where-Object id -eq $a[3])}}
    return @{status=200;body=@{totalFound=$all.Count;content=$all}}
 }
 $script:writes++
 if($script:failure){return @{status=$script:failure}}
 if($Method -eq 'POST'){
    $item=ConvertFrom-Json -InputObject $Body
    $item|Add-Member id ('r'+$script:writes)
    if($k -eq 'job-properties'){$item|Add-Member active $false}
    $script:db[$k]+=$item
    return @{status=201;body=$item}
 }
 $item=$all[0]
 if($Method -eq 'PATCH'){$item.label=($Body|ConvertFrom-Json).value}
 if($Method -eq 'PUT'){$item.active=$true}
 return @{status=200;body=$item}
}
$cred=@{mode='key';secret='synthetic';expires=[datetime]::UtcNow.AddHours(1)}
function PlanRow($k,$m,$label,$ref=''){
 $row=@{apiCompany='tenant1';kind=$k;mode=$m;label=$label;reference=$ref;category='job';visible=$false;parent='Brand'}
 return @{inputRow=$row;review=(New-ConfigReview $cred $company $row);expires=[datetime]::UtcNow.AddMinutes(2)}
}
function SendRow($p){$result=Invoke-ConfigDecision $cred $company $p;Check ($result.state -eq 'VERIFIED') 'Verification failed'}
try{
 Check ((PlanRow processes Analyze '' Standard).review.previous.subStatuses.NEW[0] -eq 'Pending') 'Hiring detail'
 Check ($script:writes -eq 0) 'Analyze wrote'
 SendRow (PlanRow departments Create 'Finance')
 Check ((PlanRow departments Create ' finance ').review.status -eq 'EXISTING_NAME_REVIEW') 'Duplicate'
 SendRow (PlanRow fields Create 'Old')
 SendRow (PlanRow fields Update 'Brand' 'Old')
 SendRow (PlanRow fields Activate '' 'Brand')
 SendRow (PlanRow values Create 'A')
 SendRow (PlanRow values Update 'Alpha' 'A')
 $script:paginate=1
 Check (@(Get-ConfigList $cred '/configuration/job-properties/r2/values').Count -eq 2) 'Page missing'
 $script:paginate=2
 Reject {Get-ConfigList $cred '/configuration/job-properties/r2/values'} DUPLICATE
 $script:paginate=0
 $script:identity='wrong';Reject {PlanRow departments Create 'Sales'} TENANT;$script:identity='tenant1'
 $p=PlanRow departments Create 'HR';$p.expires=[datetime]::UtcNow.AddMinutes(-2)
 Reject {SendRow $p} EXPIRED
 $p=PlanRow departments Create 'HR';$p.inputRow.label='Other';Reject {SendRow $p} DRIFT
 $p=PlanRow departments Create 'HR';$script:failure=429
 Reject {SendRow $p} HOLD_RATE_LIMIT
 Reject {SendRow $p} HOLD
 Check ($script:writes -eq 7) 'Write retried'
 Reject {Invoke-ConfigDecision $cred $company $null -Reconcile} HOLD
 $script:db.departments+=@{id='saved';label='HR'}
 Check ((Invoke-ConfigDecision $cred $company $null -Reconcile).state -eq 'RECONCILED_STATE') 'Recovery'
 Check ($script:writes -eq 7) 'Recovery wrote'
 "$script:count configuration checks passed"
}finally{if(Test-Path $env:LOCALAPPDATA){Remove-Item -Recurse -Force $env:LOCALAPPDATA}}
