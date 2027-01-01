# Inspect only. No imports, setup, network requests, tenant actions or credential access.
$ErrorActionPreference='Stop'
$root=$PSScriptRoot
$manifest=Get-Content -LiteralPath (Join-Path $root 'SHA256SUMS.json') -Raw -Encoding UTF8|ConvertFrom-Json
foreach($entry in $manifest.PSObject.Properties){
 $p=Join-Path $root $entry.Name
 if(!(Test-Path -LiteralPath $p -PathType Leaf)){throw ('Missing file '+$entry.Name)}
 if((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash -ine $entry.Value){throw ('Changed file '+$entry.Name)}
}
$pages=@(Get-ChildItem -LiteralPath (Join-Path $root 'pages') -Filter '*.txt')
if($pages.Count -ne 6){throw 'Expected six pages.'}
foreach($p in $pages){
 $t=[IO.File]::ReadAllText($p.FullName)
 if($t -match 'System\.RunPower' -or $t -notmatch '# \[ControlRepository\]\[PowerAutomateDesktop\]' -or $t -match '(?<!\r)\n'){throw ('Page format differs in '+$p.Name)}
}
$workerLine=([IO.File]::ReadAllLines((Join-Path $root 'pages/RuntimeSetup.txt')))[7].Trim()
if($workerLine -cne 'File.ReadTextFromFile.ReadText File: WorkerReply Encoding: File.TextFileEncoding.UTF8 Content=> PowershellOutput'){throw 'Invalid RuntimeSetup worker read action.'}
function Test-Parser([string]$Name,[string]$Text){
 $tokens=$null;$issues=$null
 [void][System.Management.Automation.Language.Parser]::ParseInput($Text,[ref]$tokens,[ref]$issues)
 if($issues.Count){throw ($Name+' line '+$issues[0].Extent.StartLineNumber+' '+$issues[0].Message)}
}
foreach($asset in Get-ChildItem -LiteralPath (Join-Path $root 'runtime') -Filter '*.ps1'){Test-Parser $asset.Name ([IO.File]::ReadAllText($asset.FullName))}
foreach($name in @('Copy-PAD-Page.ps1','Test-Readiness.ps1')){
 Test-Parser $name ([IO.File]::ReadAllText((Join-Path $root $name)))
}
$inline=Get-Content -LiteralPath (Join-Path $root 'tests\inline.json') -Raw -Encoding UTF8|ConvertFrom-Json
foreach($i in $inline){Test-Parser $i.page $i.script}
Write-Output ('File checks and static PowerShell parsing passed on '+$PSVersionTable.PSVersion.ToString()+'.')
Write-Output 'Designer paste, browser controls and tenant behavior require separate testing.'

& (Join-Path $root 'tests/guard51.ps1')
