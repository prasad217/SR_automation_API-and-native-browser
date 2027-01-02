param([string]$padRunFolder,[string]$padReceiveId,[string]$padReceiveKind,[string]$padReceiveIndex,[string]$padReceiveLength,[string]$padReceiveChunk)
$ErrorActionPreference='Stop'
try{
$dir=$padRunFolder
$dir=[IO.Path]::GetFullPath($dir)
if(!(Test-Path -LiteralPath $dir -PathType Container)){throw 'Run directory missing.'}
function PacketPath([string]$Id,[string]$Kind){
 if($Id -cnotmatch '^[a-f0-9]{32}$' -or $Kind -notin @('frame','tick','response')){throw 'Invalid transfer identifier.'}
 return (Join-Path $dir ('transport-'+$Kind+'-'+$Id+'.b64'))
}

$id=$padReceiveId;$kind=$padReceiveKind;$index=[int]$padReceiveIndex;$length=[int]$padReceiveLength
$chunk=$padReceiveChunk
if($index -lt 0 -or $length -lt 1 -or $length -gt 536870912){throw 'Invalid output packet parameters.'}
$start=[long]$index*12000;$expected=[int][Math]::Min(12000,$length-$start)
if($expected -le 0 -or $chunk.Length -ne $expected -or $chunk -cnotmatch '^[A-Za-z0-9+/]+={0,2}$'){throw 'Output packet length or format differs.'}
$p=PacketPath $id $kind
if($index -eq 0){$stream=[IO.File]::Open($p,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)}
else{$stream=[IO.File]::Open($p,[IO.FileMode]::Append,[IO.FileAccess]::Write,[IO.FileShare]::None)}
try{if($stream.Length -ne $start){throw 'Output packet chunk order differs.'};$bytes=[Text.Encoding]::ASCII.GetBytes($chunk);$stream.Write($bytes,0,$bytes.Length);$stream.Flush()}finally{$stream.Dispose()}
@{status='READY'}|ConvertTo-Json -Compress
}catch{@{status='ERROR';message=$_.Exception.Message}|ConvertTo-Json -Compress}
