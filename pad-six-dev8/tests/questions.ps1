$ErrorActionPreference='Stop'
. "$PSScriptRoot/../runtime/windows.ps1"
$cfg=@{action='start';modules=@('screening_questions','job_specific_questions');mode='Create';browserConfirm=$true;tenant='testco';qFast=$true}
$set=Convert-SRHybridSettings $cfg $null
if($set.policy.freeTextSize -cne 'Small' -or !$set.policy.diversityBlankNo -or !$set.policy.questionTabsOnly){throw 'Wrong default settings'}
$cfg.qSize='Large';$cfg.qDiversity=$false;$cfg.qComma=$true
$alt=Convert-SRHybridSettings $cfg $null
if($alt.policy.freeTextSize -cne 'Large' -or $alt.policy.diversityBlankNo -or !$alt.policy.commaOptions){throw 'Override ignored'}
$cfg.qDiversity='false';$ok=$false
try{Convert-SRHybridSettings $cfg $null|Out-Null}catch{$ok=$true}
if(!$ok){throw 'Expected invalid checkbox to be rejected'}
$file="$PSScriptRoot/data/question-layout.xlsx"
$normal=Read-SRWorkbook $file -SkipDocuments -SelectedModules $set.modules
$fast=Read-SRWorkbook $file -SkipDocuments -SelectedModules $set.modules -QuestionSheetsOnly
$sec=Read-SRWorkbook "$PSScriptRoot/data/question-sections.xlsx" -SkipDocuments -SelectedModules @('screening_questions') -QuestionSheetsOnly
if($normal.sheets.Count -ne 51 -or $fast.sheets.Count -ne 2){throw 'Sheet selection error'}
$failed=$false
try{Read-SRWorkbook $file -SkipDocuments -SelectedModules @('question_sets') -QuestionSheetsOnly|Out-Null}catch{$failed=$true}
if(!$failed){throw 'Missing selected tab was ignored'}
@{settings=$set;book=$fast;sections=$sec;before=($normal|ConvertTo-Json -Compress -Depth 60).Length;after=($fast|ConvertTo-Json -Compress -Depth 60).Length}|ConvertTo-Json -Depth 80 -Compress
