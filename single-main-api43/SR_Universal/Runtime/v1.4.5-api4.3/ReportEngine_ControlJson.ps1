param([string]$padRunFolder,[string]$padReceiveId,[string]$padReceiveKind,[string]$padReceiveLength,[string]$padReceiveLastIndex,[string]$padReceiveInline,[string]$padEngineCycle,[string]$padTickCodec,[string]$padLibraryTransferId)
$ErrorActionPreference='Stop'
try{
$dir=$padRunFolder
$dir=[IO.Path]::GetFullPath($dir)
if(!(Test-Path -LiteralPath $dir -PathType Container)){throw 'Run directory missing.'}
$runtime=Join-Path $env:LOCALAPPDATA 'SR_Universal\Runtime\v1.4.5-api4.3'
function Get-SRVerifiedFile([string]$Name,[string]$Expected){
 $p=Join-Path $runtime $Name
 if(!(Test-Path -LiteralPath $p -PathType Leaf)){throw ('Missing runtime file: '+$Name)}
 if((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant() -ne $Expected){throw ('Runtime SHA-256 differs: '+$Name)}
 return $p
}
. (Get-SRVerifiedFile 'windows.ps1' '0f2b5bc58fd7f88fd3d75b42906dda0852c0d04f8e4eeb7d4d2a9528be5718bc')
function Read-Checkpoint {
 $p=Join-Path $dir 'checkpoint.json'
 $f=Get-Content -LiteralPath $p -Raw -Encoding UTF8|ConvertFrom-Json
 if($f.version -ne '1.3.3' -or !$f.runId -or [IO.Path]::GetFullPath([string]$f.runDir) -ine $dir){throw 'Run checkpoint identity differs.'}
 return $f
}
function Set-Progress([string]$Stage,[string]$Detail){
 Write-SRAtomic (Join-Path $dir 'progress.json') (ConvertTo-Json -InputObject @{stage=$Stage;detail=$Detail;updatedAt=[DateTime]::UtcNow.ToString('o')} -Compress)
}
function PacketPath([string]$Id,[string]$Kind){
 if($Id -cnotmatch '^[a-f0-9]{32}$' -or $Kind -notin @('frame','tick','response')){throw 'Invalid transfer identifier.'}
 return (Join-Path $dir ('transport-'+$Kind+'-'+$Id+'.b64'))
}

function Read-OutputPacket {
 $id=$padReceiveId;$kind=$padReceiveKind;$length=[int]$padReceiveLength;$last=[int]$padReceiveLastIndex
 if($length -lt 1 -or $length -gt 536870912){throw 'Output packet outside supported size.'}
 if($last -lt 0){$b64=$padReceiveInline}else{$p=PacketPath $id $kind;$b64=[IO.File]::ReadAllText($p,[Text.Encoding]::ASCII)}
 if($b64.Length -ne $length -or $b64 -cnotmatch '^[A-Za-z0-9+/]+={0,2}$'){throw 'Incomplete automation response packet.'}
 return $b64
}
function Remove-OutputPacket {
 if([int]$padReceiveLastIndex -ge 0){$p=PacketPath $padReceiveId $padReceiveKind;if(Test-Path -LiteralPath $p -PathType Leaf){Remove-Item -LiteralPath $p -Force}}
}

Set-Progress 'PROCESS_TICK' ('cycle '+[string]$padEngineCycle)
$b64=Read-OutputPacket
if($padTickCodec -eq 'gzip'){
 $mem=[IO.MemoryStream]::new([Convert]::FromBase64String($b64),$false)
 $gz=[IO.Compression.GZipStream]::new($mem,[IO.Compression.CompressionMode]::Decompress)
 $reader=[IO.StreamReader]::new($gz,[Text.Encoding]::ASCII)
 try{$b64=$reader.ReadToEnd()}finally{$reader.Dispose();$mem.Dispose()}
}
$tick=ConvertFrom-SRB64 $b64;$disk=Read-Checkpoint
if($tick.frame.runId -cne $disk.runId -or [IO.Path]::GetFullPath([string]$tick.frame.runDir) -ine $dir -or $tick.frame.cursor -ne $disk.cursor){throw 'Tick identity differs from saved checkpoint.'}
$template=[IO.File]::ReadAllText((Get-SRVerifiedFile 'dashboard.html' 'e07ec518dd5470ed83c6f63beeba3708a124151b1c08a963534a73946927f4ea'),[Text.Encoding]::UTF8)
if($tick.kind -eq 'NEED_CONTEXT'){
 Write-SRAtomic (Join-Path $dir 'transport-context-required.flag') $disk.runId
 $result=@{status='CONTINUE';frameB64=''}
}else{
 $result=Invoke-SRProcessTick $b64 $template
 # No large frame or request is returned through PAD. The original function saved the checkpoint.
 $result.frameB64='';$result.requestB64=''
}
Remove-OutputPacket
$p=PacketPath $padLibraryTransferId 'frame';if(Test-Path -LiteralPath $p -PathType Leaf){Remove-Item -LiteralPath $p -Force}
Set-Progress ([string]$result.status) ('cycle '+[string]$padEngineCycle+$(if($result.message){'; '+[string]$result.message}else{''}))
$result|ConvertTo-Json -Depth 10 -Compress
}catch{@{status='ERROR';message=$_.Exception.Message}|ConvertTo-Json -Compress}
