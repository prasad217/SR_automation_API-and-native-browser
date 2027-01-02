param([string]$padRunFolder,[string]$padLibraryTransferId,[string]$padUploadIndex,[string]$padLibraryLength,[string]$padLibraryHash)
$ErrorActionPreference='Stop'
try{
$dir=$padRunFolder
$dir=[IO.Path]::GetFullPath($dir)
if(!(Test-Path -LiteralPath $dir -PathType Container)){throw 'Run directory missing.'}
function PacketPath([string]$Id,[string]$Kind){
 if($Id -cnotmatch '^[a-f0-9]{32}$' -or $Kind -notin @('frame','tick','response')){throw 'Invalid transfer identifier.'}
 return (Join-Path $dir ('transport-'+$Kind+'-'+$Id+'.b64'))
}

$id=$padLibraryTransferId;$index=[int]$padUploadIndex;$length=[int]$padLibraryLength
if($index -lt 0 -or $length -lt 1){throw 'Invalid frame chunk parameters.'}
$p=PacketPath $id 'frame';if($index -eq 0 -and (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash -cne $padLibraryHash){throw 'Staged frame hash differs.'};$stream=[IO.File]::OpenRead($p)
$scripts=New-Object 'System.Collections.Generic.List[string]'
try{
 if($stream.Length -ne $length){throw 'Frame staging length differs.'}
 # One worker reply provides up to eight browser actions, each at the original size.
 $limit=[math]::Min([long]$index+8,[long][math]::Ceiling($length/65536.0))
 if($index -ge $limit){throw 'Frame chunk outside staging file.'}
 for(;$index -lt $limit;$index++){
 $start=[long]$index*65536;if($start -ge $length){throw 'Frame chunk outside staging file.'}
 $count=[int][Math]::Min(65536,$length-$start);$part=New-Object byte[] $count
 [void]$stream.Seek($start,[IO.SeekOrigin]::Begin);$read=0
 while($read -lt $count){$n=$stream.Read($part,$read,$count-$read);if($n -le 0){throw 'Incomplete frame read.'};$read+=$n}
$chunk=[Text.Encoding]::ASCII.GetString($part)
if($chunk -cnotmatch '^[A-Za-z0-9+/]+={0,2}$'){throw 'Invalid staged Base64 chunk.'}
$js="function ExecuteScript(){const id='"+$id+"',i="+$index+",s='"+$chunk+"';if(i===0)window.__SRPadFrame={id,parts:[],length:0};const p=window.__SRPadFrame;if(!p||p.id!==id||p.parts.length!==i)throw Error('Frame chunk order differs');p.parts.push(s);p.length+=s.length;return 'OK';}"
 $scripts.Add($js)
 }
}finally{$stream.Dispose()}
@{status='READY';scripts=$scripts.ToArray();last=($scripts.Count-1)}|ConvertTo-Json -Depth 3 -Compress
}catch{@{status='ERROR';message=$_.Exception.Message}|ConvertTo-Json -Compress}
