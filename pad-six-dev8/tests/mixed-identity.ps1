param([string]$Root)
$ErrorActionPreference='Stop'
$env:LOCALAPPDATA=$Root
. "$PSScriptRoot/../runtime/windows.ps1"
function Start-Process($FilePath,$ArgumentList){
 if($ArgumentList){[IO.File]::WriteAllText("$script:Root/url",$ArgumentList[1])}
 elseif((Split-Path $FilePath -Leaf) -ceq 'run.html'){[IO.File]::WriteAllText("$script:Root/live",$FilePath)}
 else{throw 'Unexpected extra window'}
}
function Invoke-WebRequest($Uri,$Method,$Headers,$Body,$UseBasicParsing,$TimeoutSec,$MaximumRedirection,$ErrorAction,$ContentType){
 if($Method -cne 'GET' -or $Headers['X-SmartToken'] -cne 'fictional-key-for-testing-only'){throw 'Unexpected operation'}
 $res=switch(([Uri]$Uri).AbsolutePath){
 '/configuration/company' {'{"identifier":"DemoCareers-Test2","name":"Demo Test 2"}'}
 '/configuration/access-groups' {'{"content":[],"totalFound":0}'}
 '/configuration/job-ad-fields' {
  $mode=[IO.File]::ReadAllText("$script:Root/probe")
  if($mode -eq 'denied'){return @{StatusCode=403;Content='{}'}}
  if($mode -eq 'missing'){'{}'}else{'{"companyId":"0123456789abcdef01234567","fields":{}}'}
 }
 default{throw 'Unexpected endpoint'}
 }
 return @{StatusCode=200;Content=$res;RawContentLength=$res.Length}
}
$boot=Invoke-SRHybridBootstrap "$PSScriptRoot/../runtime/operation-selector.html"
if($boot.status -ne 'READY' -or $boot.apiOnly){throw 'Mixed preview failed'}
$dir=$boot.runDir
$frame=Read-SRHead "$dir/checkpoint.json"
if($frame.settings.policy.apiIdentifier -cne 'DemoCareers-Test2' -or $frame.settings.tenantId -cne '0123456789abcdef01234567' -or $frame.settings.modules.Count -ne 4){throw 'Incorrect target'}
$cred=Read-SRPublicCredential $frame
Assert-SRBrowserCompany $cred $frame.settings.tenantId
$choice=Show-SRResolution @{tasks=@();creates=@();catalog=@();target='Demo'} $dir
if(!$choice){throw 'Missing decision'}
$plan=@{ops=@(@{operation='CREATE';name='Synthetic <test>';module='screening_questions';status='READY'})}
if(Confirm-StudioPlan 'Synthetic approval' $dir $plan){throw 'Decline ignored'}
if(!(Confirm-StudioPlan 'Second synthetic approval' $dir $plan)){throw 'Approval not received'}
Set-SRRunStatus $dir 'COMPLETE' 'Simulation only'
'PASS verified two identifiers, four selected modules, explicit decline and approval, no writes.'
