# Local selector operations. The browser never supplies HTTP methods, paths or request bodies.
function Get-ConfigError($Status){
    switch([int]$Status){
        401 {'AUTHENTICATION'} 403 {'PERMISSION'} 429 {'RATE_LIMIT'}
        404 {'NOT_FOUND'} 405 {'UNSUPPORTED'} 0 {'TRANSPORT'}
        default {if($Status -ge 500){'SERVER'}else{'VALIDATION'}}
    }
}
function Get-ConfigRecord($Credential,$Path){
    $r=Invoke-SRPublicRequest $Credential 'GET' $Path $null
    if($r.status -ne 200){throw (Get-ConfigError $r.status)}
    return $r.body
}
function Assert-ConfigIdentity($Credential,$Company){
    if(!$Credential -or !$Company.id -or (Get-ConfigRecord $Credential '/configuration/company').identifier -cne $Company.id){throw 'TENANT'}
}
function Get-ConfigId($Value){
    if($Value -isnot [string] -or $Value -cnotmatch '^[a-zA-Z0-9_-]{1,100}$'){throw 'IDENTITY'}
    return $Value
}
function Get-ConfigList($Credential,$Path){
    $seen=New-Object 'Collections.Generic.HashSet[string]'
    $tokens=New-Object 'Collections.Generic.HashSet[string]'
    $paged=$Path.EndsWith('/values')
    $url=if($paged){$Path+'?pageSize=200'}else{$Path}
    $rows=New-Object Collections.Generic.List[object]
    for($i=0;$i -lt 100;$i++){
        $page=Get-ConfigRecord $Credential $url
        if($page.content -isnot [array]){throw 'INCOMPLETE'}
        if(!$i){$total=$page.totalFound}
        if($page.totalFound -ne $total -or ($null -ne $total -and $total -isnot [int] -and $total -isnot [long])){throw 'INCOMPLETE'}
        foreach($item in $page.content){
            if(!$seen.Add((Get-ConfigId $item.id))){throw 'DUPLICATE'}
            $rows.Add($item)
        }
        if(!$page.nextPageId){
            if(($null -eq $total -and !$paged) -or ($null -ne $total -and $total -ne $rows.Count)){throw 'INCOMPLETE'}
            return $rows.ToArray()
        }
        if(!$paged -or !$page.content.Count -or $page.nextPageId -isnot [string] -or $page.nextPageId.Length -gt 2048 -or !$tokens.Add($page.nextPageId)){throw 'INCOMPLETE'}
        $url=$Path+'?pageSize=200&pageId='+[Uri]::EscapeDataString($page.nextPageId)
    }
    throw 'INCOMPLETE'
}
function Get-ConfigKey([string]$Value){return ($Value.Normalize([Text.NormalizationForm]::FormKC).Trim() -replace '\s+',' ').ToLowerInvariant()}
function Resolve-ConfigItem($Items,$Ref){
    $key=Get-ConfigKey $Ref
    if(!$key){throw 'IDENTITY'}
    $found=@($Items|Where-Object{$_.id -ceq $Ref -or (Get-ConfigKey $_.label) -ceq $key -or (Get-ConfigKey $_.name) -ceq $key})
    if($found.Count -ne 1){throw 'IDENTITY'}
    return $found[0]
}
# A snapshot belongs to one verified company and one planning/verification wave.
function Get-ConfigCachedList($Credential,$Path,$Snapshot){
    if($null -eq $Snapshot){return Get-ConfigList $Credential $Path}
    if(!$Snapshot.ContainsKey($Path)){$Snapshot[$Path]=@(Get-ConfigList $Credential $Path)}
    return $Snapshot[$Path]
}
function Find-ConfigLabel($Items,$Path,$Label,$Snapshot){
    $key=Get-ConfigKey $Label
    if($null -eq $Snapshot){return $Items|Where-Object{(Get-ConfigKey $_.label) -eq $key}}
    $indexKey='label-index:'+$Path
    if(!$Snapshot.ContainsKey($indexKey)){
        $index=@{}
        foreach($item in $Items){
            $name=Get-ConfigKey $item.label
            if(!$index.ContainsKey($name)){$index[$name]=New-Object Collections.Generic.List[object]}
            $index[$name].Add($item)
        }
        $Snapshot[$indexKey]=$index
    }
    if($Snapshot[$indexKey].ContainsKey($key)){return $Snapshot[$indexKey][$key].ToArray()}
}
function New-ConfigReview($Credential,$Company,$InputRow,$Snapshot=$null){
    if($null -eq $Snapshot){Assert-ConfigIdentity $Credential $Company}
    $kind=$InputRow.kind;$mode=$InputRow.mode
    if($InputRow.apiCompany -cne $Company.id -or $kind -cnotin @('departments','fields','values','processes') -or $mode -cnotin @('Analyze','Create','Update','Activate')){throw 'VALIDATION'}
    $base='/configuration/job-properties'
    $path=switch($kind){
        'departments' {'/configuration/departments'}
        'fields' {$base}
        'processes' {'/configuration/hiring-processes'}
        'values' {
            $parent=Resolve-ConfigItem @(Get-ConfigCachedList $Credential $base $Snapshot) $InputRow.parent
            if($mode -ne 'Analyze' -and $parent.active -ne $true){throw 'PARENT'}
            $base+'/'+$parent.id+'/values'
        }
    }
    $items=@(Get-ConfigCachedList $Credential $path $Snapshot)
    $label=([string]$InputRow.label).Trim()
    $review=[ordered]@{company=$Company.id;kind=$kind;mode=$mode;path=$path;method='GET';status='READ_ONLY';body=$null;previous=$null;id=$null;label=$label}
    if($mode -ne 'Create'){
        $item=Resolve-ConfigItem $items $InputRow.reference
        $review.id=$item.id
        $review.path=$path+'/'+$item.id
        if($kind -ne 'values'){
            $item=Get-ConfigRecord $Credential $review.path
            if($item.id -cne $review.id){throw 'IDENTITY'}
        }
        $review.previous=[ordered]@{label=$item.label;name=$item.name;active=$item.active;archived=$item.archived;category=$item.category;visible=$item.visible}
        if($kind -eq 'processes'){$review.previous['subStatuses']=$item.subStatuses}
        if($mode -eq 'Analyze'){return $review}
        if($kind -eq 'fields' -and $mode -eq 'Activate'){
            if($item.active -isnot [bool]){throw 'VALIDATION'}
            if($item.active){$review.status='EXISTING';return $review}
            $review.method='PUT';$review.path+='/activation';$review.status='READY';return $review
        }
        if($mode -ne 'Update' -or $kind -notin @('fields','values') -or $item.archived -or !$item.label){throw 'UNSUPPORTED'}
    }
    if(!$label -or $label.Length -gt 200 -or $label -match '[\x00-\x1f]'){throw 'VALIDATION'}
    $hits=@(Find-ConfigLabel $items $path $label $Snapshot)
    if($hits.Count -gt 1 -or ($hits.Count -and $mode -eq 'Update' -and $hits[0].id -cne $review.id)){throw 'DUPLICATE'}
    if($kind -eq 'processes'){throw 'UNSUPPORTED'}
    if($hits.Count){$review.id=$hits[0].id;$review.status='EXISTING_NAME_REVIEW';return $review}
    if($mode -eq 'Create'){
        $review.method='POST';$review.body=[ordered]@{label=$label}
        if($kind -eq 'fields'){
            if($InputRow.category -cnotin @('job','organization') -or $InputRow.visible -isnot [bool]){throw 'VALIDATION'}
            $review.body['category']=$InputRow.category;$review.body['visible']=$InputRow.visible
        }
    }else{
        $review.method='PATCH';$review.body=@([ordered]@{op='replace';path='/label';value=$label})
    }
    $review.status='READY'
    return $review
}
function Confirm-ConfigReadback($Credential,$Company,$Review,$ReceiptId,$Snapshot=$null){
    if($null -eq $Snapshot){Assert-ConfigIdentity $Credential $Company}
    $path=$Review.path
    if($Review.method -ne 'POST'){$path=$path -replace '/activation$','' -replace '/[^/]+$',''}
    $list=@(Get-ConfigCachedList $Credential $path $Snapshot)
    $lookup=if($Review.mode -eq 'Activate'){$Review.id}else{$Review.label}
    $saved=Resolve-ConfigItem $list $lookup
    if(($ReceiptId -and $ReceiptId -cne $saved.id) -or ($Review.id -and $Review.id -cne $saved.id)){throw 'IDENTITY'}
    if($Review.kind -ne 'values'){
        $detail=Get-ConfigRecord $Credential ($path+'/'+$saved.id)
        if($detail.id -cne $saved.id -or $detail.label -cne $saved.label){throw 'READBACK'}
        $saved=$detail
    }
    if($Review.mode -eq 'Activate'){
        if($saved.active -ne $true -or $saved.label -cne $Review.previous.label){throw 'READBACK'}
    }elseif($saved.label -cne $Review.label -or $saved.archived){throw 'READBACK'}
    if($Review.kind -eq 'fields' -and $Review.mode -eq 'Create' -and ($Review.body.category -cne $saved.category -or $saved.visible -isnot [bool] -or $Review.body.visible -ne $saved.visible)){throw 'READBACK'}
    return $saved.id
}
function Invoke-ConfigDecision($Credential,$Company,$Plan,[switch]$Reconcile){
    $tenant=Get-ConfigId $Company.id
    $root=Join-Path $env:LOCALAPPDATA 'SR_Universal/ConfigReviews'
    [void][IO.Directory]::CreateDirectory($root)
    $journal=Join-Path $root ($tenant+'.json')
    $guard=[IO.File]::Open(($journal+'.lock'),'OpenOrCreate','ReadWrite','None')
    try{
        $bulk=Join-Path $root ($tenant+'.bulk.json')
        if((Test-Path -LiteralPath $bulk) -and (Get-Content -LiteralPath $bulk -Raw -Encoding UTF8|ConvertFrom-Json).status -notin @('COMPLETE','CANCELLED')){throw 'HOLD'}
        if($Reconcile){
            $entry=Get-Content -LiteralPath $journal -Raw -Encoding UTF8|ConvertFrom-Json
            if($entry.review.company -cne $tenant){throw 'TENANT'}
        }else{
            if(Test-Path -LiteralPath $journal){throw 'HOLD'}
            if(!$Plan -or $Plan.expires -lt [DateTime]::UtcNow -or $Plan.review.status -cne 'READY' -or $Plan.review.company -cne $tenant){throw 'EXPIRED'}
            $fresh=New-ConfigReview $Credential $Company $Plan.inputRow
            if((ConvertTo-Json -InputObject $fresh -Depth 15 -Compress) -cne (ConvertTo-Json -InputObject $Plan.review -Depth 15 -Compress)){throw 'DRIFT'}
            $entry=[ordered]@{review=$fresh;intentUtc=[datetime]::UtcNow.ToString('o');receiptId=$null;state='UNCERTAIN'}
            Write-SRAtomic $journal (ConvertTo-Json -InputObject $entry -Depth 15 -Compress)
            $r=Invoke-SRPublicRequest $Credential $fresh.method $fresh.path $fresh.body
            if($r.status -notin @(200,201,204)){
                $entry.state=Get-ConfigError $r.status
                Write-SRAtomic $journal (ConvertTo-Json -InputObject $entry -Depth 15 -Compress)
                throw ('HOLD_'+$entry.state)
            }
            $entry.receiptId=$r.body.id
            Write-SRAtomic $journal (ConvertTo-Json -InputObject $entry -Depth 15 -Compress)
        }
        try{$id=Confirm-ConfigReadback $Credential $Company $entry.review $entry.receiptId}catch{throw 'HOLD'}
        $entry.state=if($Reconcile){'RECONCILED_STATE'}else{'VERIFIED'}
        $entry.receiptId=$id
        Write-SRAtomic $journal (ConvertTo-Json -InputObject $entry -Depth 15 -Compress)
        [IO.File]::Move($journal,(Join-Path $root ([guid]::NewGuid().ToString('N')+'.verified.json')))
        return $entry
    }finally{$guard.Dispose()}
}
function Read-ConfigSheet($Request){
    if($Request.sheet -isnot [string] -or !$Request.sheet.Trim() -or $Request.workbook -isnot [string] -or $Request.workbook.Length -gt 34952536){throw 'VALIDATION'}
    $bytes=[Convert]::FromBase64String($Request.workbook)
    if($bytes.Length -gt 26214400 -or $bytes.Length -lt 4 -or $bytes[0] -ne 80 -or $bytes[1] -ne 75){throw 'VALIDATION'}
    $file=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N')+'.xlsx')
    try{
        [IO.File]::WriteAllBytes($file,$bytes)
        $book=Read-SRWorkbook $file -SkipDocuments -ExactSheet $Request.sheet
        if($book.sheets.Count -ne 1 -or $book.sheets[0].state -ne 'visible'){throw 'NOT_FOUND'}
        $rows=@(foreach($row in $book.sheets[0].rows){
            if($row.hidden){continue}
            $values=[ordered]@{}
            foreach($key in $row.cells.Keys){
                $cell=$row.cells[$key]
                if(!$cell.strike -and !$cell.formula -and ![string]::IsNullOrWhiteSpace([string]$cell.value)){$values[$key]=[string]$cell.value}
            }
            if($values.Count){@{row=$row.r;cells=$values}}
        })
        return @{ok=$true;rows=$rows;sheet=$Request.sheet}
    }finally{if(Test-Path -LiteralPath $file){Remove-Item -LiteralPath $file -Force}}
}
