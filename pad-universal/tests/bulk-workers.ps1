$ErrorActionPreference='Stop'
. "$PSScriptRoot/../src/windows.ps1"
. "$PSScriptRoot/../src/public-api.ps1"
. "$PSScriptRoot/../src/configuration.ps1"
. "$PSScriptRoot/../src/bulk.ps1"
# The real runspace pool executes this local-only HTTP stub. No network calls.
function Invoke-SRPublicHttp($Method,$Path,$Headers,$Body){
    $start=[datetime]::UtcNow.Ticks
    Start-Sleep -Milliseconds 250
    $end=[datetime]::UtcNow.Ticks
    return @{status=201;body=@{id=($Path.Split('/')[-1]+'|'+$start+'|'+$end)}}
}
$cred=@{mode='key';secret='mock-only';expires=[datetime]::UtcNow.AddMinutes(5)}
$reviews=@(for($i=1;$i -le 3;$i++){@{method='POST';path='/local-test/'+$i;body=@{label='synthetic'}}})
$out=@(Invoke-SRBulkTransport $cred $reviews 3)
if($out.Count -ne 3 -or @($out|Where-Object status -ne 201).Count){throw 'Worker response mismatch'}
$times=@(foreach($r in $out){$a=$r.id.Split('|');@{index=[int]$a[0];start=[long]$a[1];end=[long]$a[2]}})
for($i=0;$i -lt 3;$i++){if($times[$i].index -ne $i+1){throw 'Response order changed'}}
$latestStart=($times|Measure-Object start -Maximum).Maximum
$earliestEnd=($times|Measure-Object end -Minimum).Minimum
if($latestStart -ge $earliestEnd){throw 'Three mocked independent workers did not overlap'}
try{Invoke-SRBulkTransport $cred $reviews 2|Out-Null;throw 'Bound not enforced'}catch{if($_.Exception.Message -ne 'VALIDATION'){throw}}
'4 worker assertions passed: actual native runspace overlap, response count/status, input order, bounded wave'
