[CmdletBinding()]
param([switch]$CheckOnly)
$ErrorActionPreference='Stop'
$relative='SR_Universal\Runtime\v1.4.5-api4.3'
$src=Join-Path $PSScriptRoot $relative
$dst=Join-Path $env:LOCALAPPDATA $relative
$expected=@{
 'DispatchRequest.js'='fab0ff0e8d9d4e4dd0f563bc8b937438ccdc08ca5d5413b7c99c682d806f976c'
 'DispatchRequest_AppendJson.ps1'='266284d1cf075efe0db9e646a816e81aea6c30e31f7ddbbe25a14a207aff0ba5'
 'DispatchRequest_ControlJson.ps1'='889735eef1e841c4ccb2fcf99fbc409d23dec01ee753616c914120a37f2ce046'
 'DispatchRequest_DispatchPacketJson.ps1'='8214769b160ca38fe190e8b28ce8a27e5573bfffdfd3482ae44acfd6236c5811'
 'LibraryLookupEngine.js'='7ac486b8d37b78f80fcfce4a2b966492e84f411c0a3422bbeb718cc8c399bac0'
 'LibraryLookupEngine_BootSyncJson.ps1'='2115a9879e8508d8759343d89492a986c3d4a1e19112c6ad2615948bc72677a4'
 'LibraryLookupEngine_LibraryPacketJson.ps1'='1d05e541be6bb8e0d2f465b5160267f6398f8d75f4b6589cad61831e1d068c19'
 'LibraryLookupEngine_UploadJson.ps1'='16605094abfe049a2b0a61abbd00b4a906f738526b56ff0af516e2fefd026707'
 'ReportEngine_AppendJson.ps1'='6a6563b2f84a058b206eaa58324b3f32de0e95a2db108b94e35a41be63a760df'
 'ReportEngine_ControlJson.ps1'='3e407e094fa7d93def816340bef638e321bc65c1a9d85ab5c8d08650c27f7131'
 'WorkbookReader_BootJson.ps1'='e6be4362c155dfaa6fbba7c7e134fa8fcf521cbca13742ceca84faabd919e8c3'
 'dashboard.html'='e07ec518dd5470ed83c6f63beeba3708a124151b1c08a963534a73946927f4ea'
 'operation-selector.html'='7aaaa536ec82477b06d61660f1a47e664c441694204cd88aeff44d4ffcad5876'
 'windows.ps1'='0f2b5bc58fd7f88fd3d75b42906dda0852c0d04f8e4eeb7d4d2a9528be5718bc'
}
function Confirm-File($File,$Hash){
 if(!(Test-Path -LiteralPath $File -PathType Leaf)){throw "Missing file $File"}
 if((Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash -ine $Hash){throw "Hash mismatch for $File. Do not overwrite it. Check the package version."}
}
# Check all conflicts before copying anything. Copy never replaces an existing file.
foreach($name in $expected.Keys){
 $target=Join-Path $dst $name
 if(!$CheckOnly){Confirm-File (Join-Path $src $name) $expected[$name]}
 if($CheckOnly -or (Test-Path -LiteralPath $target)){Confirm-File $target $expected[$name]}
}
if(!$CheckOnly){
 [void][IO.Directory]::CreateDirectory($dst)
 foreach($name in $expected.Keys){
  $target=Join-Path $dst $name
  if(!(Test-Path -LiteralPath $target)){[IO.File]::Copy((Join-Path $src $name),$target,$false)}
 }
}
foreach($name in $expected.Keys){Confirm-File (Join-Path $dst $name) $expected[$name]}
Write-Output "Verified 14 runtime files in $dst. No flow or tenant request was started."
