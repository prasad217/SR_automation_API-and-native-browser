$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../runtime/windows.ps1')
$mods=@('question_sets','screening_questions','job_specific_questions','access_groups','communication_templates')
$j=@{action='start';modules=$mods;mode='Analyze'}
if(!(Test-SRAnalyzeSelection $j)){throw 'Analyze rejected'}
foreach($a in @('bulkStep','bulkApprove','approveConfig','previewConfig','inventory','bulkResume','unrecognized')){
 if(Test-SRAnalyzeSelection (@{action=$a})){throw $a}
}
foreach($m in @('Create','Update','')){
 if(Test-SRAnalyzeSelection (@{action='start';modules=$mods;mode=$m})){throw $m}
}
foreach($m in @('application_fields','job_specific_sets','offer_templates','unknown')){
 if(Test-SRAnalyzeSelection (@{action='start';modules=($mods+$m);mode='Analyze'})){throw $m}
}
$j.resumeId='previous'
if(Test-SRAnalyzeSelection $j){throw 'Resume allowed'}
function Invoke-SRPublicRequest($Credential,$Method,$Path,$Body){
 if($Method -ne 'GET' -or $Path -ne '/configuration/company'){throw 'Unexpected mock request'}
 return @{status=$script:httpCode;body=@{}}
}
foreach($script:httpCode in @(401,403,429,503,200,0)){
 try{Test-SRPublicConnection @{} -CompanyOnly;throw 'Accepted failure'}catch{
 if($_.Exception.Message -cne ('COMPANY_'+$script:httpCode)){throw}
 $hint=Get-SRConnectionHint $_.Exception.Message
 if($script:httpCode -ge 400 -and !$hint.Contains([string]$script:httpCode)){throw 'Missing error code'}
 }
}
if((Get-SRConnectionHint 'sensitive sentinel') -match 'sentinel'){throw 'Unsanitized error'}
$sample=(Resolve-Path (Join-Path $PSScriptRoot '../samples/PAD-Analyze.xlsx')).Path
$b=Read-SRWorkbook $sample -SkipDocuments -SelectedModules $mods
if($b.sheets.Count -ne 5 -or $b.macrosExecuted -or (($b.sheets|ForEach-Object {$_.rows.Count-1}) -join ',') -ne '2,4,2,1,1'){throw 'Sample mismatch'}
Write-Output 'PASS selector guard, mock company diagnostics and 10 workbook rows'
$browserBook=Read-SRWorkbook $sample -SkipDocuments -SelectedModules @($mods|Where-Object {$_ -ne 'access_groups'})
$browserBook.path='PAD-Analyze.xlsx'
ConvertTo-Json -InputObject $browserBook -Depth 40 -Compress | node (Join-Path $PSScriptRoot 'sample51.cjs')
if($LASTEXITCODE){throw 'Sample plan failed'}
