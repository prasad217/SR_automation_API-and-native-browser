# Offline checks for malformed batches and interrupted work. Never calls a network adapter.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../scratch/SR_Universal/Runtime/v1.4.6-api4.4/windows.ps1')
function New-Read([string]$tag,[string]$path){
    return [pscustomobject]@{method='GET';transport='browser';internalApproved=$true;tag=$tag;body=$null;path=$path;write=$false;tenantId='fixture'}
}
$tmp=Join-Path ([IO.Path]::GetTempPath()) ('pad-review-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($tmp)
try{
    foreach($scenario in @('write','tenant','path','prior','duplicate','foreign','binding','reconcile','repeat','absent','oversized','timings','method')){
        $pending=[pscustomobject]@{request=(New-Read 'question-inventory' '/settings/api/screening-questions');response=$null;nonce=('a'*32)}
        $frame=[pscustomobject]@{trace=@($pending);runDir=$tmp;settings=@{modules=@('question_sets')};reconcile=$false}
        $follow=New-Read 'set-inventory' '/settings/api/criteria-question-sets'
        $extra=[pscustomobject]@{request=$follow;response=[pscustomobject]@{status=200;body=@()}}
        $response=[pscustomobject]@{status=200;body=@();padReceipt=[pscustomobject]@{nonce=$pending.nonce;extra=@($extra);ms=@(4,5)}}
        switch($scenario){
            'write' {$follow.write=$true}
            'tenant' {$follow.tenantId='different'}
            'path' {$follow.path='/settings/api/dictionary/currencies'}
            'prior' {$response.status=429}
            'duplicate' {$extra.request=$pending.request}
            'foreign' {$follow.transport='public'}
            'binding' {$response.padReceipt.nonce='0'*32}
            'reconcile' {$frame.reconcile=$true}
            'repeat' {$frame.trace=@(@{request=@{write=$true}},$pending)}
            'absent' {$response.padReceipt=$null}
            'oversized' {$response.padReceipt.extra=@($extra,$extra,$extra,$extra);$response.padReceipt.ms=@(1,2,3,4,5)}
            'timings' {$response.padReceipt.ms=@()}
            'method' {$follow.method='POST'}
        }
        $caught=$false
        try{Set-SRBrowserReceipt $frame $pending $response $true}catch{$caught=$true}
        if(!$caught -or $pending.response -or (Test-Path (Join-Path $tmp 'journal.jsonl'))){throw "Unexpected receipt acceptance for $scenario"}
    }
    $f=@{phase='DISCOVER';trace=@(@{request=@{write=$false}})}
    Reset-SRResumeTrace $f
    if(@($f.trace).Count){throw 'Incomplete discovery failed to reset'}
    $f.trace=@(@{request=@{write=$true}})
    $rejected=$false
    try{Reset-SRResumeTrace $f}catch{$rejected=$true}
    if(!$rejected){throw 'Discovery accepted an unexpected write'}
    $f.phase='EXECUTE';Reset-SRResumeTrace $f
    if(!$f.reconcile -or @($f.trace).Count){throw 'Write reconciliation lost'}
    'PASS 13 invalid receipt groups and 3 recovery checks'
}finally{Remove-Item -LiteralPath $tmp -Recurse -Force}
