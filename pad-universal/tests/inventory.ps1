$ErrorActionPreference='Stop'
. "$PSScriptRoot/../runtime/windows.ps1"
$company=@{id='dev'}
function Invoke-SRPublicRequest($Credential,$Method,$Path,$Body){
 if($Method -ne 'GET'){throw 'Unexpected write'}
 if($Path -eq '/configuration/company'){return @{status=200;body=@{identifier=$script:identity}}}
 $script:last=$Path
 return @{status=200;body=$script:data}
}
$identity='dev'
$record=@{id='id1';label='Engineering';name='Hiring';secret='hidden'}
$data=@{content=@($record);totalFound=1}
foreach($pair in @('fields:job-properties','departments:departments','processes:hiring-processes')){
 $k,$route=$pair.Split(':')
 $req=@{kind=$k;apiCompany='dev'}
 $result=Get-ConfigurationInventory 'mock' $company $req
 if($last -ne "/configuration/$route" -or $result.items.Count -ne 1 -or $result.items[0].Count -ne 2){throw 'Route or projection failed'}
}
foreach($case in @('duplicate','incomplete','tenant','path','empty')){
 $identity='dev';$req.kind='fields';$data=@{content=@($record);totalFound=1}
 switch($case){
 'duplicate' {$data.content=@($record,$record);$data.totalFound=2}
 'incomplete' {$data.totalFound=2}
 'tenant' {$identity='other'}
 'path' {$req.kind='../company'}
 'empty' {$data.content=@();$data.totalFound=0}
 }
 $blocked=$false
 try{$result=Get-ConfigurationInventory 'mock' $company $req}catch{$blocked=$true}
 if($blocked -ne ($case -ne 'empty')){throw "Unexpected $case result"}
}
'8 inventory checks passed'
