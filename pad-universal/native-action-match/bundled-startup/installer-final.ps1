$ErrorActionPreference='Stop'
$stage=$null
try {
$ErrorActionPreference='Stop'
$token='%InstallToken%'
if($token -cnotmatch '^[a-f0-9]{32}$'){throw 'Invalid local installer token.'}
$stage=Join-Path (Join-Path $env:LOCALAPPDATA 'SR_Universal\InstallStage') $token
if(!(Test-Path -LiteralPath $stage -PathType Container)){throw 'Local staging directory is missing.'}
$expected=@{
 'DispatchRequest.js'='fab0ff0e8d9d4e4dd0f563bc8b937438ccdc08ca5d5413b7c99c682d806f976c'
 'LibraryLookupEngine.js'='c1ce80c0a7ad52c0f770bda66f0008e296a56a26b806babf4af29c8b618eaaba'
 'dashboard.html'='655864a290cde4f85fe51e2fefda7340515ee7aa55c38ffe5e1648ffa87cbbf8'
 'operation-selector.html'='04bc3c3cff7a1b03282b3cb0ff9600942ceec7666fd5aa507caef676f994f92d'
 'windows.ps1'='3a62e64584725bcf432d42664cb630b351f60d4693b3df4407a300b5ab062f4b'
}
$lengths=@(6000,6000,6000,6000,6000,6000,6000,6000,6000,6000,6000,6000,6000,6000,6000,6000,6000,2206)
$runtime=Join-Path $env:LOCALAPPDATA 'SR_Universal\Runtime\v1.4.1-api3'
function Get-SRBytesHash([byte[]]$data){
 $h=[Security.Cryptography.SHA256]::Create()
 try{return [BitConverter]::ToString($h.ComputeHash($data)).Replace('-','').ToLowerInvariant()}finally{$h.Dispose()}
}
$memory=New-Object IO.MemoryStream
try {
 for($i=0;$i -lt $lengths.Count;$i++){
  $part=Join-Path $stage ('part-{0:D3}.bin' -f $i)
  if(!(Test-Path -LiteralPath $part -PathType Leaf)){throw ('Missing embedded runtime chunk: '+$i)}
  if((Get-Item -LiteralPath $part).Length -ne $lengths[$i]){throw ('Runtime chunk length differs: '+$i)}
  $bytes=[IO.File]::ReadAllBytes($part)
  $memory.Write($bytes,0,$bytes.Length)
 }
 $archiveBytes=$memory.ToArray()
}finally{$memory.Dispose()}
if($archiveBytes.Length -ne 104206 -or (Get-SRBytesHash $archiveBytes) -ne '439cd4f271c5eca0bc1d4b8320e55f8f02609b386fd4c33d34555ee7a9f4fcb6'){throw 'Bundled runtime archive SHA-256 differs. Do not continue.'}
Add-Type -AssemblyName System.IO.Compression
$memory=[IO.MemoryStream]::new($archiveBytes,$false)
$zip=$null
$verified=@{}
try {
 $zip=[IO.Compression.ZipArchive]::new($memory,[IO.Compression.ZipArchiveMode]::Read,$false)
 if($zip.Entries.Count -ne $expected.Count){throw 'Embedded runtime has an unexpected number of files.'}
 foreach($name in $expected.Keys){
  $matches=@($zip.Entries | Where-Object{$_.FullName -ceq $name})
  if($matches.Count -ne 1){throw ('Embedded runtime file missing or duplicated: '+$name)}
  $entry=$matches[0]
  if($entry.Length -lt 1 -or $entry.Length -gt 1048576){throw ('Unexpected embedded runtime file size: '+$name)}
  $entryStream=$entry.Open();$buffer=New-Object byte[] 8192;$fileMemory=New-Object IO.MemoryStream
  try {
   while(($read=$entryStream.Read($buffer,0,$buffer.Length)) -gt 0){
    if($fileMemory.Length+$read -gt 1048576){throw 'Embedded runtime expansion limit exceeded.'}
    $fileMemory.Write($buffer,0,$read)
   }
   $fileBytes=$fileMemory.ToArray()
  }finally{$entryStream.Dispose();$fileMemory.Dispose()}
  if((Get-SRBytesHash $fileBytes) -ne $expected[$name]){throw ('Embedded runtime hash differs: '+$name)}
  $verified[$name]=$fileBytes
 }
}finally{if($zip){$zip.Dispose()};$memory.Dispose()}
# All five source files are now verified. Never overwrite an installed file.
[void][IO.Directory]::CreateDirectory($runtime)
foreach($name in $expected.Keys){
 $dest=Join-Path $runtime $name
 if(Test-Path -LiteralPath $dest -PathType Leaf){
  if((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected[$name]){throw ('Refusing to overwrite differing runtime: '+$dest)}
  continue
 }
 $temp=Join-Path $runtime ('.'+$name+'.'+$token+'.tmp')
 try {
  $stream=[IO.File]::Open($temp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
  try{$fileBytes=$verified[$name];$stream.Write($fileBytes,0,$fileBytes.Length);$stream.Flush($true)}finally{$stream.Dispose()}
  if((Get-FileHash -LiteralPath $temp -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected[$name]){throw ('Local staged hash differs: '+$name)}
  try{[IO.File]::Move($temp,$dest)}catch{
   if(!(Test-Path -LiteralPath $dest -PathType Leaf) -or (Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected[$name]){throw}
  }
 }finally{if(Test-Path -LiteralPath $temp -PathType Leaf){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}}
}
foreach($name in $expected.Keys){
 $p=Join-Path $runtime $name
 if((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected[$name]){throw ('Installed runtime hash differs: '+$name)}
}
@{status='READY';message='Embedded runtime prepared and verified.'}|ConvertTo-Json -Compress
}catch{@{status='ERROR';message=$_.Exception.Message}|ConvertTo-Json -Compress}
finally{if($stage -and (Test-Path -LiteralPath $stage -PathType Container)){Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue}}