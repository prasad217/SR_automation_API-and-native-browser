$ErrorActionPreference='Stop'
. "$PSScriptRoot/../runtime/windows.ps1"
$root=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
$env:LOCALAPPDATA=$root
$company=@{id='example';name='Fixture'}
$script:options=@(@{id='first';label='Before';externalCode='keep'})
$script:count=0
function Invoke-SRPublicRequest($c,$method,$path,$body){
 $base='/configuration/candidate-properties'
 if($method -eq 'GET'){
  $parent=@{id='field';label='Channel';key='channel';type='SINGLE_SELECT'}
  $value=switch($path){
   '/configuration/company' {@{identifier='example';name='Fixture'}}
   $base {@{content=@($parent);totalFound=1}}
   "$base/field" {$parent}
   '/configuration/v2/candidate-properties/field/values?pageSize=100' {@{content=$script:options}}
   "$base/field/values/first" {$script:options[0]}
   default {throw "Unexpected GET $path"}
  }
  return @{status=200;body=$value}
 }
 $script:count++
 return @{status=$script:status;body=@{};retryAfter=2}
}
function Expect-Error($action,$msg){
 $e=$null
 try{& $action|Out-Null}catch{$e=$_.Exception.Message}
 if($e -cne $msg){throw "Expected $msg but received $e"}
}
try{
 foreach($mode in 'Create','Update'){
  foreach($http in 400,403,429,0,500){
   $env:LOCALAPPDATA=Join-Path $root "$mode-$http"
   $script:status=$http
   $row=@{kind='applicationValues';apiCompany='example';mode=$mode;label='New Label';reference='first';parent='field'}
   $plan=@{review=(New-ConfigReview @{} $company $row);inputRow=$row;expires=[datetime]::UtcNow.AddMinutes(2)}
   $before=$script:count
   Expect-Error {Invoke-ConfigDecision @{} $company $plan} ('HOLD_'+(Get-ConfigError $http))
   Expect-Error {Invoke-ConfigDecision @{} $company $plan} 'HOLD'
   if($http -in @(0,500)){
    Expect-Error {Invoke-ConfigDecision @{} $company $null -Reconcile -CloseDigest 'fake'} 'HOLD'
    Expect-Error {Invoke-ConfigDecision @{} $company $null -Reconcile} 'HOLD'
   }else{
    if($http -eq 429){
     if((Invoke-ConfigDecision @{} $company $null -Reconcile).state -ne 'WAIT_FOR_RETRY_AFTER'){throw 'Rate limit ignored'}
     Start-Sleep -Milliseconds 2100
    }
    $inspect=Invoke-ConfigDecision @{} $company $null -Reconcile
    if($inspect.state -cne 'REJECTED_UNCHANGED' -or !$inspect.digest){throw 'Preview missing'}
    Expect-Error {Invoke-ConfigDecision @{} $company $null -Reconcile -CloseDigest 'wrong'} 'EXPIRED'
    $script:options[0].label='New Label'
    Expect-Error {Invoke-ConfigDecision @{} $company $null -Reconcile -CloseDigest $inspect.digest} 'DRIFT'
    $script:options[0].label='Before'
    $result=Invoke-ConfigDecision @{} $company $null -Reconcile -CloseDigest $inspect.digest
    if($result.state -cne 'CLOSED_NO_CHANGE' -or (Test-Path "$env:LOCALAPPDATA/SR_Universal/ConfigReviews/example.json")){throw 'Not archived'}
   }
   if($script:count -ne $before+1){throw 'Unexpected replay'}
  }
 }
 function Invoke-WebRequest($Uri,$Body,$Method,$ContentType){
  $script:mime=$ContentType;$script:sent=[Text.Encoding]::UTF8.GetString($Body)
  return @{StatusCode=200;Content='{}';RawContentLength=2}
 }
 $body='[{"op":"replace","path":"/label","value":"Caf'+[char]233+'"}]'
 foreach($path in '/configuration/job-properties/abc','/configuration/job-properties/abc/values/id'){
  $result=Invoke-SRPublicHttp PATCH $path @{} $body
  if($result.status -ne 200 -or $script:mime -cne 'application/json-patch+json; charset=utf-8' -or $body -cne $script:sent){throw 'PATCH wire mismatch'}
 }
 Write-Output 'PASS 10 rejection / uncertainty scenarios plus 2 PATCH media and byte checks'
}finally{if(Test-Path $root){Remove-Item -LiteralPath $root -Recurse -Force}}
