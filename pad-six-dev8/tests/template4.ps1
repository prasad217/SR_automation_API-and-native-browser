$ErrorActionPreference='Stop'
. "$PSScriptRoot/../runtime/windows.ps1"
$base='/message-templates-api/v2/message-templates'
function Invoke-WebRequest {return @{StatusCode=200;Content=$script:response;RawContentLength=30}}
foreach($n in 0,1,2){
    $script:response=@('[]','[{"template":{"id":"a"}}]','[{"template":{"id":"a"}},{"template":{"id":"b"}}]')[$n]
    $res=Invoke-SRPublicHttp 'GET' $base @{} $null
    if($res.status -ne 200 -or $res.body -isnot [array] -or $res.body.Count -ne $n){throw "V2 array contract $n"}
}
$script:puts=0
$script:tenant='dev123'
function Read-SRPublicCredential {return @{mock=1}}
function Save-SRPublicCredential {}
function Invoke-SRPublicRequest($cred,$method,$path,$body) {
    if($method -ceq 'GET' -and $path -ceq '/configuration/company'){return @{status=200;body=@{identifier=$script:tenant;name='Test'}}}
    if($method -ceq 'GET' -and $path -ceq $base){return @{status=200;body=@()}}
    if($method -ceq 'PUT' -and $path -ceq "$base/example" -and $body.template.name -ceq 'Example'){$script:puts++;return @{status=204;body=$null}}
    throw 'Unexpected mock request'
}
$settings=Convert-SRHybridSettings @{mode='Update';modules=@('communication_templates');apiCompany='dev123';apiConfirm=$true;tenant='dev123';browserConfirm=$true} @{id='dev123'}
Test-SRRunConnection $settings @{mock=1} @{id='dev123'}
$body=@{template=@{name='Example'};criteria=@()}
$frame=@{phase='EXECUTE';cursor=0;approvedFingerprint='abc';settings=$settings;plan=@{fingerprint='abc';ops=@(@{module='communication_templates';operation='UPDATE';status='READY';verificationContract='PUBLIC_TEMPLATE_V2';baseline=@{id='example'};publicBody=$body})}}
$req=@{tag='template-v2-save';transport='public';write=$true;method='PUT';path="$base/example";tenantId='dev123';body=$body}
$res=Invoke-SRPublicPending $frame $req
if($res.status -ne 204 -or $script:puts -ne 1){throw ('Approved request failed '+($res|ConvertTo-Json))}
$req.body=@{template=@{name='Changed'}}
if((Invoke-SRPublicPending $frame $req).status -ne 403){throw 'Body drift'}
$req.body=$body
$script:tenant='other'
if((Invoke-SRPublicPending $frame $req).status -ne 403){throw 'Company drift'}
$script:tenant='dev123'
$frame.approvedFingerprint=''
if((Invoke-SRPublicPending $frame $req).status -ne 403 -or $script:puts -ne 1){throw 'Missing approval'}
Write-Output 'V2 arrays, preflight, approved mock PUT, body mismatch, company mismatch and missing approval passed'
