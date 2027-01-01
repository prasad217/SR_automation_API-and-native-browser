$ErrorActionPreference='Stop'
. "$PSScriptRoot/../runtime/windows.ps1"
$count=0
function Check($Condition,$Message){if(!$Condition){throw $Message};$script:count++}
function ReadFixture($Path){
    Read-ConfigSheet @{sheet='API Bulk';workbook=[Convert]::ToBase64String([IO.File]::ReadAllBytes($Path))}
}
$sample=Join-Path $PSScriptRoot '../samples/API_Bulk_Sample.xlsx'
$sheet=ReadFixture $sample
$rows=@(Get-BulkWorkbookRows $sheet 1)
Check ($rows.Count -eq 6) 'Bundled workbook must contain six usable rows'
foreach($r in $rows){[void](Convert-BulkRow $r @{id='test'})}
Check ($sheet.hiddenRows -eq 0) 'Sample visible rows'
$path=Join-Path ([IO.Path]::GetTempPath()) (([guid]::NewGuid().ToString('N'))+'.xlsx')
try {
    Copy-Item $sample $path
    $zip=[IO.Compression.ZipFile]::Open($path,[IO.Compression.ZipArchiveMode]::Update)
    try{
        $part=$zip.GetEntry('xl/worksheets/sheet1.xml')
        $reader=New-Object IO.StreamReader($part.Open())
        try{$xml=$reader.ReadToEnd()}finally{$reader.Dispose()}
        $part.Delete()
        [xml]$doc=$xml
        $c=$doc.SelectSingleNode("//*[local-name()='c' and @r='D2']");$c.RemoveAll();$c.SetAttribute('r','D2')
        $f=$doc.CreateElement('x','f',$doc.DocumentElement.NamespaceURI);$f.InnerText='CONCAT("Bad","Formula")';[void]$c.AppendChild($f)
        $c=$doc.SelectSingleNode("//*[local-name()='c' and @r='D3']");$c.RemoveAll();$c.SetAttribute('r','D3')
        $v=$doc.CreateElement('x','v',$doc.DocumentElement.NamespaceURI);$v.InnerText='12345678901234567';[void]$c.AppendChild($v)
        $c=$doc.SelectSingleNode("//*[local-name()='c' and @r='D4']");$c.SetAttribute('t','e');$c.FirstChild.InnerText='#VALUE!'
        $doc.SelectSingleNode("//*[local-name()='row' and @r='5']").SetAttribute('hidden','1')
        $part=$zip.CreateEntry('xl/worksheets/sheet1.xml')
        $writer=New-Object IO.StreamWriter($part.Open(),(New-Object Text.UTF8Encoding($false)))
        try{$writer.Write($doc.OuterXml)}finally{$writer.Dispose()}
    }finally{$zip.Dispose()}
    $sheet=ReadFixture $path
    $rows=@(Get-BulkWorkbookRows $sheet 1)
    Check ($sheet.hiddenRows -eq 1 -and $rows.Count -eq 5) 'Hidden row exclusion is explicit'
    Check (($rows|Where-Object row -eq 2).issue -eq 'WORKBOOK_FORMULA') 'Formula in recognized input blocked'
    Check (($rows|Where-Object row -eq 3).issue -eq 'WORKBOOK_PRECISION') 'Excel precision-loss input blocked'
    Check (($rows|Where-Object row -eq 4).issue -eq 'WORKBOOK_CELL_ERROR') 'Excel error input blocked'
    foreach($r in ($rows|Where-Object issue)){
        $errorCode='';try{[void](Convert-BulkRow $r @{id='test'})}catch{$errorCode=$_.Exception.Message}
        Check ($errorCode -eq $r.issue) 'Unsafe row must fail normalization'
    }
    $fake=@{sheet='API Bulk';rows=@(@{row=1;cells=@{A='Module';B='Operation';C='Label'}},@{row=2;cells=@{};unsafe=@{C='WORKBOOK_FORMULA'}})}
    $r=@(Get-BulkWorkbookRows $fake 1)
    Check ($r.Count -eq 1 -and $r[0].issue -eq 'WORKBOOK_FORMULA') 'Formula-only row cannot disappear'
    "$count workbook ingestion checks passed"
}finally{if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}
