# Local checks only. No browser launch, API calls or configuration changes.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../runtime/windows.ps1')
$mods=@('question_sets','screening_questions','job_specific_questions','access_groups')
foreach($mode in @('Analyze','Create','Update')){
    $selection=@{action='start';modules=$mods;mode=$mode;browserConfirm=$true;apiConfirm=$true;apiCompany='dev123';tenant='dev123'}
    if(!(Test-SRWorkbookSelection $selection)){throw "Selection rejected $mode"}
    $settings=Convert-SRHybridSettings $selection @{id='dev123';name='DEV'}
    if($settings.mode -cne $mode -or !$settings.requireCompleteSets -or !$settings.localPreflight){throw 'Mode or policies changed'}
}
foreach($action in @('delete','send','unrecognized')){
    if(Test-SRWorkbookSelection @{action=$action}){throw "Unexpected endpoint $action"}
}
foreach($invalid in @(
    @{action='start';mode='Update';modules=@('communication_templates','communication_templates')},
    @{action='start';mode='Delete';modules=$mods},
    @{action='start';mode='Create';modules=@('unknown')},
    @{action='start';mode='Update';modules=$mods;resumeId='stale';stopped=$false}
)){
    if(Test-SRWorkbookSelection $invalid){throw 'Invalid selection accepted'}
}
$frame=@{settings=$settings;phase='EXECUTE';approvedFingerprint='mock';reconcile=$false}
function Check-Route([string]$Tag,[string]$Method,[bool]$Expected){
    $r=@{tag=$Tag;method=$Method;transport='browser';tenantId='dev123';write=$true;internalApproved=$true;body=@{operation='UPDATE';existingId='example1';question=@{scope='library'};active=$true}}
    if($Tag -eq 'public-group-save'){$r.transport='public'}
    $actual=$true
    try{Assert-SRWriteRoute $frame $r}catch{$actual=$false}
    if($actual -ne $Expected){throw "Unexpected route decision $Tag $Method"}
}
Check-Route 'write-set' 'PUT' $true
Check-Route 'write-question-ui' 'UI' $true
Check-Route 'public-group-save' 'PUT' $true
Check-Route 'public-group-save' 'POST' $false
Check-Route 'write-set' 'POST' $false
Check-Route 'write-question-api' 'POST' $false
$frame.settings.mode='Create'
Check-Route 'write-set' 'POST' $true
Check-Route 'write-set' 'PUT' $false
Check-Route 'write-question-api' 'POST' $true
Check-Route 'write-jssq' 'POST' $true
Check-Route 'write-question-ui' 'UI' $false
Check-Route 'activate-set' 'PUT' $true
Check-Route 'public-group-save' 'POST' $true
Check-Route 'communication-create' 'POST' $false
$frame.settings.modules+=@('communication_templates')
Check-Route 'communication-create' 'POST' $true
$frame.phase='APPROVAL'
Check-Route 'write-set' 'POST' $false
$frame.phase='EXECUTE'
$frame.reconcile=$true
Check-Route 'write-set' 'POST' $false
$frame.reconcile=$false
$frame.settings.mode='Analyze'
Check-Route 'write-set' 'POST' $false
foreach($name in @('01_Create.xlsx','02_Update.xlsx')){
    $file=Join-Path $PSScriptRoot ('../samples/'+$name)
    $book=Read-SRWorkbook $file -SkipDocuments -SelectedModules @('screening_questions')
    if($book.sheets.Count -ne 1 -or $book.sheets[0].rows.Count -ne 2 -or $book.sheets[0].rows[1].cells.E.value -cne 'Custom'){throw 'Workbook test failed'}
}
Write-Output 'PASS DEV7 selector, write routing and sample workbook checks.'
