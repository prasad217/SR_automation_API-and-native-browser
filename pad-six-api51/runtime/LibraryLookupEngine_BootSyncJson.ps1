param([string]$padRunFolder,[string]$padFrameB64)
$ErrorActionPreference='Stop'
try{
$dir=$padRunFolder
$dir=[IO.Path]::GetFullPath($dir)
if(!(Test-Path -LiteralPath $dir -PathType Container)){throw 'Run directory missing.'}
$runtime=Join-Path $env:LOCALAPPDATA 'SR_Universal\Runtime\v1.5.1-dev2'
function Get-SRVerifiedFile([string]$Name,[string]$Expected){
 $p=Join-Path $runtime $Name
 if(!(Test-Path -LiteralPath $p -PathType Leaf)){throw ('Missing runtime file: '+$Name)}
 if((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant() -ne $Expected){throw ('Runtime SHA-256 differs: '+$Name)}
 return $p
}
. (Get-SRVerifiedFile 'windows.ps1' '81a101b5e4eabfb724d6e38b8499c85f405bea40693936ef71e360d31060125a')
function Read-Checkpoint {
 $p=Join-Path $dir 'checkpoint.json'
 $f=Get-Content -LiteralPath $p -Raw -Encoding UTF8|ConvertFrom-Json
 if($f.version -ne '1.5.1-dev2' -or !$f.runId -or [IO.Path]::GetFullPath([string]$f.runDir) -ine $dir){throw 'Run checkpoint identity differs.'}
 return $f
}
function Set-Progress([string]$Stage,[string]$Detail){
 Write-SRAtomic (Join-Path $dir 'progress.json') (ConvertTo-Json -InputObject @{stage=$Stage;detail=$Detail;updatedAt=[DateTime]::UtcNow.ToString('o')} -Compress)
}
$fresh=ConvertFrom-SRB64 $padFrameB64
$disk=Read-Checkpoint
if($fresh.runId -cne $disk.runId -or $fresh.contextHash -cne $disk.contextHash -or $fresh.cursor -ne $disk.cursor -or [IO.Path]::GetFullPath([string]$fresh.runDir) -ine $dir -or $fresh.phase -ne $disk.phase){throw 'Bootstrap checkpoint differs. Stop and resume the correct checkpoint.'}
if($fresh.phase -eq 'EXECUTE'){Enter-SRTenantLock $fresh}
Save-SRCheckpoint $fresh
@{status='READY'}|ConvertTo-Json -Compress
}catch{@{status='ERROR';message=$_.Exception.Message}|ConvertTo-Json -Compress}
