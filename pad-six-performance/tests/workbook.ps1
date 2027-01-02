# Run only against the repository sample.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../scratch/SR_Universal/Runtime/v1.4.6-api4.4/windows.ps1')
$sample=(Resolve-Path (Join-Path $PSScriptRoot '../samples/API44_Sample_Workbook.xlsx')).Path
$expected=@{'Screening Questions'=2;'Access Groups'=2;'Screening Question Sets'=4}
foreach($case in @(
 @{modules=@('screening_questions','question_sets','access_groups');count=3}
 @{modules=@('question_sets');count=2}
 @{modules=@('access_groups');count=1}
)){
 $book=Read-SRWorkbook $sample -SkipDocuments -SelectedModules $case.modules
 if($book.sheets.Count -ne $case.count -or $book.macrosExecuted){throw 'Sheet selection failed'}
 foreach($sheet in $book.sheets){
  if(!$expected.ContainsKey($sheet.name) -or $sheet.rows.Count -ne ($expected[$sheet.name]+1)){throw 'Unexpected sample records'}
 }
 if($case.count -eq 2 -and $book.sheets.name -contains 'Access Groups'){throw 'Unselected group sheet'}
 if($case.count -eq 1 -and $book.sheets[0].name -ne 'Access Groups'){throw 'Group sheet missing'}
 Write-Output ('PASS {0} sheets in {1:N0} ms' -f $case.count,$book.parseMilliseconds)
}
