param([string]$Ready,[string]$Root)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../src/windows.ps1"
. "$PSScriptRoot/../src/public-api.ps1"
. "$PSScriptRoot/../src/configuration.ps1"
. "$PSScriptRoot/../src/bulk.ps1"
. "$PSScriptRoot/../src/public-bootstrap.ps1"
$env:LOCALAPPDATA=$Root
$script:departments=@()
function Start-Process($FilePath,$ArgumentList){[IO.File]::WriteAllText($Ready,[string]$ArgumentList[1])}
function Read-ConfigSheet($Request){
 return @{sheet='API Bulk';rows=@(
  @{row=1;cells=@{A='Module';B='Operation';C='Label'}},
  @{row=2;cells=@{A='Departments';B='Create';C='Mock A'}},
  @{row=3;cells=@{A='Departments';B='Create';C='Mock B'}}
 )}
}
function Invoke-SRPublicRequest($Credential,$Method,$Path,$Body){
 if($Method -ne 'GET'){throw 'Unexpected send'}
 if($Path -eq '/configuration/company'){return @{status=200;body=@{identifier='fixture';name='Mock DEV'}}}
 if($Path -eq '/configuration/departments'){return @{status=200;body=@{totalFound=$script:departments.Count;content=$script:departments}}}
 if($Path -match '^/configuration/departments/(.+)$'){return @{status=200;body=($script:departments|Where-Object id -eq $Matches[1])}}
 throw 'Unexpected route'
}
function Invoke-SRBulkTransport($Credential,$Reviews,$Workers){
 foreach($review in $Reviews){
  $id='mock'+($script:departments.Count+1)
  $script:departments+=@{id=$id;label=$review.body.label}
  @{status=201;id=$id}
 }
}
Invoke-SRHybridBootstrap "$PSScriptRoot/../src/operation-selector.html"|Out-Null
