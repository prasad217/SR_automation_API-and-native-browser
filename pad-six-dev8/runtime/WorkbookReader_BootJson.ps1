try {
$ErrorActionPreference='Stop'
$runtime=Join-Path $env:LOCALAPPDATA 'SR_Universal\Runtime\v1.5.1-dev8.2'
$expected=@{
 'LibraryLookupEngine.js'='f8d32e2177c7e46ebc0bcd61789f91182ecc1835d57c1798563b8489928ad695'
 'DispatchRequest.js'='2cef91709b1cf7df84b1787dd5974b20f1317e561916af9a224c1ccc2885b0c3'
 'windows.ps1'='bf0b91afe0a52cfc348b56f2a576d7c5e3ce3ffc58b3f9b803112c9dd2a75813'
 'operation-selector.html'='16b69812ca456035ff92926b8824f1697f812ff4241d07afef258a86f33c7c5b'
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
