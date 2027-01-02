# Optional grammar check against the locally installed PAD version. No UI or flow execution.
param([Parameter(Mandatory=$true)][string]$PadDotnetDirectory)
$ErrorActionPreference='Stop'
$d=Join-Path $PadDotnetDirectory 'Microsoft.Flow.RPA.Desktop.Robin.Language.dll'
if((Get-AuthenticodeSignature -LiteralPath $d).Status -ne 'Valid'){throw 'Expected a signed PAD parser.'}
$a=[Reflection.Assembly]::LoadFrom($d)
$t=$a.GetType('Microsoft.Flow.RPA.Desktop.Robin.Language.Parsing.LangParser',$true)
function Get-ActionCount([string]$text){
 $parser=[Activator]::CreateInstance($t,@($false))
 $stmts=$parser.GetStatements($text,$false)
 if($parser.Errors.Count){throw 'Parser reported an error.'}
 return $stmts.Count
}
$rejected=$false
try{$null=Get-ActionCount "SET Missing TO"}catch{$rejected=$true}
if(!$rejected){throw 'Negative control failed.'}
$root=Split-Path $PSScriptRoot -Parent
$expected=(Get-Content -Raw (Join-Path $root 'results/pages.json')|ConvertFrom-Json).pages
$total=0
foreach($page in Get-ChildItem (Join-Path $root 'pages/*.txt')){
 # The PAD clipboard repository footer is JSON metadata, validated by pages.py.
 $body=([IO.File]::ReadAllText($page.FullName) -split '# \[ControlRepository\]')[0]
 $n=Get-ActionCount $body
 if($n -ne $expected.($page.BaseName).actions){throw ('Count mismatch '+$page.Name)}
 $total+=$n
 Write-Output "$($page.Name) $n statements"
}
Write-Output "PASS $total statements with $($a.GetName().Version). Invalid SET rejected. Grammar only."
