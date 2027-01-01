try {
$ErrorActionPreference='Stop'
$runtime=Join-Path $env:LOCALAPPDATA 'SR_Universal\Runtime\v1.5.1-dev2'
$expected=@{
 'LibraryLookupEngine.js'='59c5f85a049bd58ca29d1a2d1ce896549f1c7510cf9b4e4aaad7c7ab81a8f0de'
 'DispatchRequest.js'='2cef91709b1cf7df84b1787dd5974b20f1317e561916af9a224c1ccc2885b0c3'
 'windows.ps1'='81a101b5e4eabfb724d6e38b8499c85f405bea40693936ef71e360d31060125a'
 'operation-selector.html'='97e2c16f16d0f02c47f30981d72ce675e577d6060761c05c9128105897389d30'
 'dashboard.html'='efdfc51bc06e806c8a2eeab9fb9684eb03eae0e3698b160f8006f355fe1c7fa4'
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
