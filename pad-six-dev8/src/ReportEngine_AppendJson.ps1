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
# Each browser result has a dot prefix. PAD passes the last zero-based index.
if($index -lt 0 -or $length -lt 1 -or $length -gt 536870912 -or $padReceiveChunk.Length -gt 96008 -or !$padReceiveChunk.StartsWith('.')){throw 'Invalid output packet parameters.'}
$parts=$padReceiveChunk.Substring(1).Split('.')
$first=$index+1-$parts.Length
if($parts.Length -gt 8 -or $first -lt 0){throw 'Invalid output batch range.'}
for($j=0;$j -lt $parts.Length;$j++){
 $offset=[long]($first+$j)*12000
 $expected=[int][Math]::Min(12000,$length-$offset)
 if($expected -le 0 -or $parts[$j].Length -ne $expected -or $parts[$j] -cnotmatch '\A[A-Za-z0-9+/]+={0,2}\z' -or ($offset+$expected -lt $length -and $parts[$j].Contains('='))){throw 'Output packet length or format differs.'}
}
$start=[long]$first*12000
$chunk=$parts -join ''
$p=PacketPath $id $kind
if($first -eq 0){$stream=[IO.File]::Open($p,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)}
else{$stream=[IO.File]::Open($p,[IO.FileMode]::Open,[IO.FileAccess]::Write,[IO.FileShare]::None)}
try{if($stream.Length -ne $start){throw 'Output packet chunk order differs.'};$stream.Position=$start;$bytes=[Text.Encoding]::ASCII.GetBytes($chunk);$stream.Write($bytes,0,$bytes.Length);$stream.Flush()}finally{$stream.Dispose()}
@{status='READY'}|ConvertTo-Json -Compress
}catch{@{status='ERROR';message=$_.Exception.Message}|ConvertTo-Json -Compress}
