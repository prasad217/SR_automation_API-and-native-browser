try {
$ErrorActionPreference='Stop'
$runtime=Join-Path $env:LOCALAPPDATA 'SR_Universal\Runtime\v1.5.1-dev2'
$expected=@{
 'LibraryLookupEngine.js'='b486d6b9e4487ee34931ab7c6aed06b3a29f6286b94bf70274d44e57e68dd6ce'
 'DispatchRequest.js'='2cef91709b1cf7df84b1787dd5974b20f1317e561916af9a224c1ccc2885b0c3'
 'windows.ps1'='0f2b5bc58fd7f88fd3d75b42906dda0852c0d04f8e4eeb7d4d2a9528be5718bc'
 'operation-selector.html'='7aaaa536ec82477b06d61660f1a47e664c441694204cd88aeff44d4ffcad5876'
 'dashboard.html'='e07ec518dd5470ed83c6f63beeba3708a124151b1c08a963534a73946927f4ea'
}
function Get-SRVerifiedFile([string]$Name,[string]$Expected){
 $p=Join-Path $runtime $Name
 if(!(Test-Path -LiteralPath $p -PathType Leaf)){throw ('Missing runtime file: '+$p)}
 if((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant() -ne $Expected){throw ('Runtime SHA-256 differs: '+$Name)}
 return $p
}
. (Get-SRVerifiedFile 'windows.ps1' $expected['windows.ps1'])
$script:SRSelectorPath=Get-SRVerifiedFile 'operation-selector.html' $expected['operation-selector.html']
Invoke-SRHybridBootstrap $script:SRSelectorPath | ConvertTo-Json -Depth 10 -Compress
}catch [OperationCanceledException]{@{status='CANCELLED';message='Workbook import cancelled.'}|ConvertTo-Json -Compress}
catch{@{status='ERROR';message=$_.Exception.Message}|ConvertTo-Json -Compress}
