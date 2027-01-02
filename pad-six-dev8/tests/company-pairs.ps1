$ErrorActionPreference='Stop'
. "$PSScriptRoot/../runtime/windows.ps1"
$j=@{modules=@('access_groups');mode='Create';apiConfirm=$true;apiCompany='demo'}
$set=Convert-SRHybridSettings $j @{id='demo';name='Demo'}
$b=Read-SRWorkbook "$PSScriptRoot/../samples/Group_Company_Pairs.xlsx" -SkipDocuments -SelectedModules $set.modules
@{book=$b;settings=$set}|ConvertTo-Json -Compress -Depth 70
