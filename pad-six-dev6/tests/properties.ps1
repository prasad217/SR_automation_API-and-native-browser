# Exercise the production allowlist and JSON wire format. No outbound network.
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../runtime/windows.ps1"
$company=@{id='dev6fixture';name='Synthetic'}
$cred=@{mode='key';secret='offline-test-value-only';expires=[datetime]::UtcNow.AddHours(1)}
$env:LOCALAPPDATA=Join-Path ([IO.Path]::GetTempPath()) ('sr-props-'+[guid]::NewGuid().ToString('N'))
$script:parent=@{id='field1';key='channel';label='Trial Channel';type='SINGLE_SELECT'}
$script:options=@(@{id='first';label='Central';externalCode='fixed'})
$script:tenant=$company.id
$script:checks=0;$script:writes=0;$script:loop=$false;$script:lose=$false
function Verify($condition,$why){if(!$condition){throw $why};$script:checks++}
function Reject($action,$code){$msg='';try{& $action|Out-Null}catch{$msg=$_.Exception.Message};Verify ($msg -eq $code) "Expected $code got $msg"}
function Invoke-WebRequest($Uri,$Method,$Headers,$Body,$UseBasicParsing,$TimeoutSec,$MaximumRedirection,$ErrorAction,$ContentType){
 if(!$Uri.StartsWith('https://api.smartrecruiters.com/')){throw 'HOST'}
 $route=([uri]$Uri).PathAndQuery
 $root='/configuration/candidate-properties'
 $values="$root/field1/values"
 $page='/configuration/v2/candidate-properties/field1/values?pageSize=100'
 if($Method -ceq 'GET'){
  if($route -ceq '/configuration/company'){$data=@{identifier=$script:tenant;name='Synthetic'}}
  elseif($route -ceq $root){$data=@{totalFound=1;content=@($script:parent)}}
  elseif($route -ceq "$root/field1"){$data=$script:parent}
  elseif($route -ceq '/configuration/offer-properties'){$data=@{categories=@(@{id='contract';properties=@(@{key='period';label='Contract period';required=$true;type='TEXT'})})}}
  elseif($route -ceq $page){$data=@{content=@($script:options[0]);nextPageId='a+b/='}}
  elseif($route -ceq ($page+'&pageId=a%2Bb%2F%3D')){$data=@{content=@($script:options|Select-Object -Skip 1);nextPageId=if($script:loop){'a+b/='}else{$null}}}
  elseif($route.StartsWith("$values/")){$data=$script:options|Where-Object id -ceq $route.Split('/')[-1]}
  else{throw "Unexpected GET $route"}
 }else{
  $script:writes++
  if($Body -isnot [byte[]] -or $ContentType -cne 'application/json; charset=utf-8'){throw 'WIRE'}
  $payload=[Text.Encoding]::UTF8.GetString($Body)|ConvertFrom-Json
  if(@($payload.PSObject.Properties).Count -ne 1 -or !$payload.label){throw 'BODY'}
  if($Method -ceq 'POST' -and $route -ceq $values){
   $data=@{id='option'+$script:writes;label=$payload.label;externalCode='source'};$script:options+=@($data)
  }elseif($Method -ceq 'PUT' -and $route.StartsWith("$values/")){
   $data=$script:options|Where-Object id -ceq $route.Split('/')[-1];$data.label=$payload.label
  }else{throw "Unexpected write $route"}
  if($script:lose){throw 'Response lost'}
 }
 return @{StatusCode=200;Content=(ConvertTo-Json -InputObject $data -Depth 10 -Compress);RawContentLength=99}
}
# No network in worker runspaces. Exercise the serial path through the same wire fixture.
function Invoke-SRBulkTransport($Credential,$Reviews,$Workers){
 foreach($r in $Reviews){
  $result=Invoke-SRPublicRequest $Credential $r.method $r.path $r.body
  @{status=$result.status;id=$result.body.id;retryAfter=0}
 }
}
function Preview($row){
 $review=New-ConfigReview $cred $company $row
 return @{review=$review;inputRow=$row;expires=[datetime]::UtcNow.AddMinutes(5)}
}
function Result($row){Invoke-ConfigDecision $cred $company (Preview $row)}
try{
 $a=Get-ConfigurationInventory $cred $company @{kind='applications';apiCompany=$company.id}
 Verify ($a.items.Count -eq 1 -and $a.items[0].type -ceq 'SINGLE_SELECT') 'Application inventory'
 $o=Get-ConfigurationInventory $cred $company @{kind='offers';apiCompany=$company.id}
 Verify ($o.items[0].id -ceq 'contract/period' -and $o.items[0].required) 'Offer inventory'
 $row=@{apiCompany=$company.id;kind='applicationValues';parent='Trial Channel';mode='Create';label=('Caf'+[char]233)}
 $entry=Result $row
 Verify ($entry.state -eq 'VERIFIED' -and $entry.receiptId -eq 'option1' -and $script:options[1].label -ceq $row.label) 'Create'
 Verify ((Preview $row).review.status -eq 'EXISTING_NAME_REVIEW' -and $script:writes -eq 1) 'Duplicate'
 $row.reference='option1';$row.mode='Update';$row.label='Edited'
 $plan=Preview $row
 $script:parent.type='TEXT'
 Reject {Invoke-ConfigDecision $cred $company $plan} SELECTION_REQUIRED
 $script:parent.type='MULTI_SELECT'
 Reject {Preview $row} SINGLE_SELECT_REQUIRED
 $script:parent.type='SINGLE_SELECT'
 $script:tenant='another'
 Reject {Invoke-ConfigDecision $cred $company $plan} TENANT
 $script:tenant=$company.id
 $script:loop=$true
 Reject {Preview $row} INCOMPLETE
 $script:loop=$false
 $entry=Result $row
 Verify ($entry.state -eq 'VERIFIED' -and $entry.receiptId -eq 'option1' -and $script:options[1].label -ceq 'Edited') 'Update'
 Verify ((Preview $row).review.status -ne 'READY' -and $script:writes -eq 2) 'Repeat'
 $row.label='Central'
 Reject {Preview $row} DUPLICATE
 $row.label='Recovered';$script:lose=$true
 Reject {Result $row} HOLD_TRANSPORT
 $script:lose=$false
 $entry=Invoke-ConfigDecision $cred $company $null -Reconcile
 Verify ($entry.state -eq 'RECONCILED_STATE' -and $entry.receiptId -eq 'option1' -and $script:writes -eq 3) 'Reconcile'
 foreach($mode in 'Create','Update'){
  $file="$PSScriptRoot/../samples/API_Application_$mode.xlsx"
  $sheet=Read-ConfigSheet @{sheet='API Bulk';workbook=[Convert]::ToBase64String([IO.File]::ReadAllBytes($file))}
  $rows=@(Get-BulkWorkbookRows $sheet 1)
  $p=New-BulkPlan $cred $company $rows
  Verify ($p.steps.Count -eq 3 -and $p.steps[0].state -eq 'READ_ONLY' -and $p.steps[1].state -eq 'READ_ONLY' -and $p.steps[2].state -eq 'PENDING') "Bulk preview $mode $($p.steps.code)"
  $p=Start-BulkRun $cred $company $p 1
  $p=Invoke-BulkStep $cred $company $p.id -Owner $p.owner
  Verify ($p.status -eq 'COMPLETE' -and $p.steps[2].state -eq 'VERIFIED' -and $p.steps[2].receiptId -eq 'option4') "Bulk $mode $($p.status) $($p.steps.code)"
  $again=New-BulkPlan $cred $company $rows
  Verify ($again.steps[2].state -eq 'SKIPPED_EXISTING') "Repeat $mode $($again.steps[2].state) $($again.steps[2].code)"
 }
 Verify ($script:writes -eq 5 -and $script:options[2].label -ceq 'Demo North') 'Expected five fixture requests'
 Write-Output "$script:checks application field and offer checks passed"
}finally{
 if((Split-Path $env:LOCALAPPDATA -Leaf) -match '^sr-props-[a-f0-9]{32}$' -and (Test-Path $env:LOCALAPPDATA)){Remove-Item -LiteralPath $env:LOCALAPPDATA -Recurse -Force}
}

