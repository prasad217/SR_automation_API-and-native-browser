try {
$ErrorActionPreference='Stop'
$runtime=Join-Path $env:LOCALAPPDATA 'SR_Universal\Runtime\v1.5.1-dev8.1'
$expected=@{
 'LibraryLookupEngine.js'='ff417aa6de2ddb506752afd62851a2fc35f062a4214c271a34d86db7c3dfd500'
 'DispatchRequest.js'='2cef91709b1cf7df84b1787dd5974b20f1317e561916af9a224c1ccc2885b0c3'
 'windows.ps1'='88bf53a2fe2dee1b9354eecfee0c37ec4fecb27b8cf1cda5dda505240765f52d'
 'operation-selector.html'='140ac3df28b0b22cadfba44805882249d397f4ac1ba75e632c9044b9178ecedb'
 'dashboard.html'='80af681c12ac3ab0d89e3e77a9c640284f66cce6f50fa353e5ca72c96ee4ab7e'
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
