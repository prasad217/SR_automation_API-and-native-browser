try {
$ErrorActionPreference='Stop'
$runtime=Join-Path $env:LOCALAPPDATA 'SR_Universal\Runtime\v1.5.1-dev7'
$expected=@{
 'LibraryLookupEngine.js'='f2c1cf2423a3d40f4b8ebbbd0adc299508f9335c80a910b7e68e057aec125322'
 'DispatchRequest.js'='2cef91709b1cf7df84b1787dd5974b20f1317e561916af9a224c1ccc2885b0c3'
 'windows.ps1'='461894e92a105d5dfb13659f65139680383d6bda8855f5b30ccb9367db41e08e'
 'operation-selector.html'='566086c7b3031a2d2bc770335e2a0d31fd1fbcc60811b13ec1f95c082ed58b8d'
 'dashboard.html'='8fd28caa9853dfa2e102e9fa14485ce1569b2c679974d255b20125184ec89531'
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
