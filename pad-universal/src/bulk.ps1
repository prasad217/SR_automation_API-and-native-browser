# API4: server-owned bulk plans, dependency waves and durable intent checkpoints.
# No credentials, auth headers or raw vendor bodies are persisted.
function Get-BulkCode($ErrorRecord){$m=$ErrorRecord.Exception.Message;if($m -cmatch '^[A-Z_]{2,40}$'){return $m};return 'UNAVAILABLE'}
function Get-BulkWorkbookRows($Sheet,[int]$HeaderRow){
    $headers=@{
      module='kind'; resource='kind'; kind='kind'; operation='mode'; mode='mode'; action='mode';
      reference='reference'; existingid='reference'; existingname='reference'; recordid='reference';
      label='label'; newlabel='label'; name='label'; parent='parent'; parentfield='parent'; parentfieldid='parent';
      category='category'; visible='visible'
    }
    $map=@{};$header=@($Sheet.rows|Where-Object{$_.row -eq $HeaderRow})
    if($header.Count -ne 1){throw 'HEADER'}
    foreach($col in $header[0].cells.Keys){
        $key=([string]$header[0].cells[$col]).ToLowerInvariant() -replace '[^a-z0-9]',''
        if($headers.ContainsKey($key)){
            $field=$headers[$key];if($map.ContainsKey($field)){throw 'HEADER'};$map[$field]=$col
        }
    }
    if(!$map.ContainsKey('kind') -or !$map.ContainsKey('mode')){throw 'HEADER'}
    $rows=@(foreach($r in $Sheet.rows){
        if($r.row -le $HeaderRow){continue}
        $o=[ordered]@{row=[int]$r.row;sheet=$Sheet.sheet}
        foreach($field in @('kind','mode','reference','label','parent','category','visible')){
            $o[$field]=if($map.ContainsKey($field)){[string]$r.cells[$map[$field]]}else{''}
        }
        # Do not silently ignore a partial row, including invalid/missing identity.
        if(@($o.Values|Select-Object -Skip 2|Where-Object{([string]$_).Trim()}).Count){$o}
    })
    if(!$rows.Count -or $rows.Count -gt 1000){throw 'ROW_LIMIT'}
    return $rows
}
function Convert-BulkRow($Row,$Company){
    $kind=switch((Get-ConfigKey $Row.kind) -replace '[ _-]',''){
        {$_ -in @('department','departments')} {'departments'}
        {$_ -in @('jobfield','jobfields','fields','field')} {'fields'}
        {$_ -in @('jobfieldvalue','jobfieldvalues','values','value')} {'values'}
        {$_ -in @('hiringprocess','hiringprocesses','processes')} {'processes'}
        default {throw 'UNSUPPORTED'}
    }
    $mode=switch(Get-ConfigKey $Row.mode){'create'{'Create'} 'update'{'Update'} 'activate'{'Activate'} 'analyze'{'Analyze'} default{throw 'VALIDATION'}}
    $visible=$false
    if($kind -eq 'fields' -and $mode -eq 'Create'){
        switch(Get-ConfigKey $Row.visible){'yes'{$visible=$true} 'true'{$visible=$true} 'no'{$visible=$false} 'false'{$visible=$false} default{throw 'VISIBLE_REQUIRED'}}
    }
    if($mode -ne 'Create' -and !([string]$Row.reference).Trim()){throw 'IDENTITY'}
    if($mode -in @('Create','Update') -and (!([string]$Row.label).Trim() -or ([string]$Row.label).Trim().Length -gt 200 -or [string]$Row.label -match '[\x00-\x1f]')){throw 'VALIDATION'}
    if($kind -eq 'values' -and !([string]$Row.parent).Trim()){throw 'PARENT'}
    return [ordered]@{apiCompany=$Company.id;kind=$kind;mode=$mode;reference=([string]$Row.reference).Trim();label=([string]$Row.label).Trim();parent=([string]$Row.parent).Trim();category=(Get-ConfigKey $Row.category);visible=$visible}
}
function New-BulkStep($Id,$Row,$Request,$Phase){
    return [ordered]@{id=$Id;source=@{row=$Row.row;sheet=$Row.sheet};phase=$Phase;request=$Request;dependsOn='';parentStep='';review=$null;state='PENDING';code='';receiptId='';sentReview=$null;generated=$false;http=0}
}
function Set-BulkReview($Step,$Review){
    $Step.review=$Review
    if($Review.status -eq 'READ_ONLY'){$Step.state='READ_ONLY';$Step.receiptId=$Review.id}
    elseif($Review.status -ne 'READY'){$Step.state='SKIPPED_EXISTING';$Step.receiptId=$Review.id;$Step.code=$Review.status}
}
function New-BulkPlan($Credential,$Company,$Rows){
    Assert-ConfigIdentity $Credential $Company
    if(!$Rows -or @($Rows).Count -gt 1000){throw 'ROW_LIMIT'}
    $cache=@{};$steps=New-Object 'Collections.Generic.List[object]';$pendingFields=@{};$activations=@{};$targetKeys=@{};$generated=@{}
    # Normalize first; plan non-value records before value dependencies, independent of sheet order.
    $index=0
    foreach($row in $Rows){
        $index++;$s=New-BulkStep ('row-'+$index) $row $null 0
        try{$s.request=Convert-BulkRow $row $Company;if($s.request.kind -eq 'values'){$s.phase=2}}
        catch{$s.state='INVALID';$s.code=Get-BulkCode $_}
        $steps.Add($s)
    }
    foreach($s in @($steps|Where-Object{$_.state -eq 'PENDING' -and $_.phase -eq 0})){
        try{
            $r=New-ConfigReview $Credential $Company $s.request $cache
            Set-BulkReview $s $r
            if($s.state -eq 'PENDING' -and $s.request.kind -eq 'fields' -and $s.request.mode -eq 'Create'){
                $k=Get-ConfigKey $s.request.label
                if($pendingFields.ContainsKey($k)){throw 'DUPLICATE_INPUT'};$pendingFields[$k]=$s
            }
            if($s.state -eq 'PENDING' -and $s.request.kind -eq 'fields' -and $s.request.mode -eq 'Activate'){$activations[$r.id]=$s}
        }catch{$s.state='INVALID';$s.code=Get-BulkCode $_}
    }
    foreach($s in @($steps|Where-Object{$_.state -eq 'PENDING' -and $_.phase -eq 2})){
        try{
            $parentKey=Get-ConfigKey $s.request.parent
            if($pendingFields.ContainsKey($parentKey)){
                if($s.request.mode -ne 'Create'){throw 'PARENT_NEW_CREATE_ONLY'}
                $parent=$pendingFields[$parentKey]
                if(!$generated.ContainsKey($parent.id)){
                    $a=New-BulkStep ('activate-'+$parent.id) $parent.source ([ordered]@{apiCompany=$Company.id;kind='fields';mode='Activate';reference='';label='';parent='';category='';visible=$false}) 1
                    $a.parentStep=$parent.id;$a.dependsOn=$parent.id;$a.generated=$true
                    $a.review=@{status='DEFERRED';action='Activate new field if required';parent=$parent.request.label}
                    $generated[$parent.id]=$a;$steps.Add($a)
                }
                $s.parentStep=$parent.id;$s.dependsOn=$generated[$parent.id].id
                $s.review=@{status='DEFERRED';action='Create value after verified field activation';parent=$parent.request.label;label=$s.request.label}
            }else{
                $p=Resolve-ConfigItem @(Get-ConfigCachedList $Credential '/configuration/job-properties' $cache) $s.request.parent
                $s.request.parent=$p.id
                if($p.active -ne $true -and $s.request.mode -ne 'Analyze'){
                    if(!$activations.ContainsKey($p.id)){throw 'PARENT'}
                    $s.dependsOn=$activations[$p.id].id
                    # Preview against the exact existing value list now; activation is separately approved.
                    # Do not pretend an unavailable parent was active: defer only new creates.
                    if($s.request.mode -ne 'Create'){throw 'PARENT_NEW_CREATE_ONLY'}
                    $items=@(Get-ConfigCachedList $Credential ('/configuration/job-properties/'+$p.id+'/values') $cache)
                    $hits=@($items|Where-Object{(Get-ConfigKey $_.label) -eq (Get-ConfigKey $s.request.label)})
                    if($hits.Count){throw 'DUPLICATE'}
                    $s.review=@{status='DEFERRED';action='Create value after approved existing field activation';parent=$p.id;label=$s.request.label}
                }else{Set-BulkReview $s (New-ConfigReview $Credential $Company $s.request $cache)}
            }
        }catch{$s.state='INVALID';$s.code=Get-BulkCode $_}
    }
    # Reject repeated write targets, including conflicting rename/activation of the same existing identity.
    foreach($s in @($steps|Where-Object{$_.state -eq 'PENDING' -and !$_.generated})){
        $r=$s.request;$resource=$r.kind+'|'+$(if($s.parentStep){$s.parentStep}else{Get-ConfigKey $r.parent})
        $keys=@()
        if($r.mode -in @('Create','Update')){$keys+=($resource+'|label|'+(Get-ConfigKey $r.label))}
        if($r.mode -in @('Update','Activate')){$keys+=($resource+'|id|'+$s.review.id)}
        foreach($key in $keys){
            if($targetKeys.ContainsKey($key)){$s.state='INVALID';$s.code='DUPLICATE_INPUT';$targetKeys[$key].state='INVALID';$targetKeys[$key].code='DUPLICATE_INPUT'}
            else{$targetKeys[$key]=$s}
        }
    }
    return [ordered]@{schema='API4-BULK-1';id=[guid]::NewGuid().ToString('N');company=$Company.id;companyName=$Company.name;createdUtc=[DateTime]::UtcNow.ToString('o');status='PREVIEW';workers=1;steps=@($steps.ToArray()|Sort-Object phase);approvedUtc='';updatedUtc=''}
}
function Get-BulkRoot(){ $path=Join-Path $env:LOCALAPPDATA 'SR_Universal/ConfigReviews';[void][IO.Directory]::CreateDirectory($path);return $path }
function Get-BulkPath($Company){return Join-Path (Get-BulkRoot) ((Get-ConfigId $Company.id)+'.bulk.json')}
function Open-BulkGuard($Company){return [IO.File]::Open((Join-Path (Get-BulkRoot) ((Get-ConfigId $Company.id)+'.json.lock')),'OpenOrCreate','ReadWrite','None')}
function Save-BulkState($Company,$Plan){$Plan.updatedUtc=[DateTime]::UtcNow.ToString('o');Write-SRAtomic (Get-BulkPath $Company) (ConvertTo-Json -InputObject $Plan -Depth 30 -Compress)}
function Read-BulkState($Company,$RunId=''){
    $p=Get-BulkPath $Company
    if(!(Test-Path -LiteralPath $p)){throw 'NOT_FOUND'}
    $plan=Get-Content -LiteralPath $p -Raw -Encoding UTF8|ConvertFrom-Json
    if($plan.schema -cne 'API4-BULK-1' -or $plan.company -cne $Company.id -or ($RunId -and $plan.id -cne $RunId)){throw 'IDENTITY'}
    return $plan
}
function Assert-BulkNoLegacyOwner($Company){
    $dir=Join-Path $env:LOCALAPPDATA 'SR_Universal/Locks';[void][IO.Directory]::CreateDirectory($dir)
    $h=[BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($Company.id))).Replace('-','')
    foreach($file in Get-ChildItem -LiteralPath $dir -Filter '*.json'){
        $owner=Get-Content -LiteralPath $file.FullName -Raw|ConvertFrom-Json
        if($file.BaseName -ieq $h -or $owner.identityMode -eq 'VISIBLE_TEST_LABEL'){throw 'LEGACY_RUN_ACTIVE'}
    }
}
function Start-BulkRun($Credential,$Company,$Plan,[int]$Workers){
    Assert-ConfigIdentity $Credential $Company
    if($Workers -lt 1 -or $Workers -gt 3 -or $Plan.company -cne $Company.id -or $Plan.status -cne 'PREVIEW' -or @($Plan.steps|Where-Object{$_.state -eq 'INVALID'}).Count -or !@($Plan.steps|Where-Object{$_.state -eq 'PENDING'}).Count){throw 'VALIDATION'}
    $guard=Open-BulkGuard $Company;$admission=$null
    try{
        $dir=Join-Path $env:LOCALAPPDATA 'SR_Universal/Locks';[void][IO.Directory]::CreateDirectory($dir)
        $admission=[IO.File]::Open((Join-Path $dir 'admission.guard'),'OpenOrCreate','ReadWrite','None')
        Assert-BulkNoLegacyOwner $Company
        if(Test-Path -LiteralPath (Join-Path (Get-BulkRoot) ($Company.id+'.json'))){throw 'HOLD'}
        $p=Get-BulkPath $Company
        if(Test-Path -LiteralPath $p){
            $old=Read-BulkState $Company
            if($old.status -notin @('COMPLETE','CANCELLED')){throw 'HOLD'}
            [IO.File]::Move($p,(Join-Path (Get-BulkRoot) ($old.id+'.bulk.archive.json')))
        }
        $Plan.status='APPROVED';$Plan.workers=$Workers;$Plan.approvedUtc=[DateTime]::UtcNow.ToString('o')
        Save-BulkState $Company $Plan
        return $Plan
    }finally{if($admission){$admission.Dispose()};$guard.Dispose()}
}
# One bounded wave; only the server creates approved HTTP requests.
# Workers do not retry writes or save credentials; parent owns intent and readback.
function Invoke-SRBulkTransport($Credential,$Reviews,[int]$Workers){
    $headers=Get-SRPublicHeaders $Credential
    if($Workers -lt 1 -or $Workers -gt 3 -or @($Reviews).Count -gt $Workers){throw 'VALIDATION'}
    $source=(Get-Command Invoke-SRPublicHttp -CommandType Function).Definition
    $pool=[runspacefactory]::CreateRunspacePool(1,$Workers);$pool.Open()
    $calls=New-Object 'Collections.Generic.List[object]'
    try{
        foreach($r in $Reviews){
            $ps=[PowerShell]::Create();$ps.RunspacePool=$pool
            $script={param($definition,$method,$path,$headers,$body)
                $ErrorActionPreference='Stop'
                try{
                    Set-Item -Path Function:Invoke-SRPublicHttp -Value ([scriptblock]::Create($definition))
                    $response=Invoke-SRPublicHttp $method $path $headers $body
                    @{status=[int]$response.status;id=[string]$response.body.id;retryAfter=[int]$response.retryAfter}
                }catch{@{status=0;id='';retryAfter=0}}
            }
            $body=if($null -ne $r.body){ConvertTo-Json -InputObject $r.body -Depth 20 -Compress}else{$null}
            [void]$ps.AddScript($script.ToString()).AddArgument($source).AddArgument($r.method).AddArgument($r.path).AddArgument($headers).AddArgument($body)
            $calls.Add(@{ps=$ps;async=$ps.BeginInvoke()})
        }
        foreach($call in $calls){
            try{$out=@($call.ps.EndInvoke($call.async));if($out.Count -eq 1){$out[0]}else{@{status=0;id='';retryAfter=0}}}
            catch{@{status=0;id='';retryAfter=0}}
        }
    }finally{foreach($call in $calls){$call.ps.Dispose()};$pool.Dispose()}
}
function Get-BulkFreshReview($Credential,$Company,$Step,$Plan,$Cache){
    $request=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $Step.request -Depth 10 -Compress)
    if($Step.review.status -eq 'DEFERRED'){
        if($Step.parentStep){
            $parent=@($Plan.steps|Where-Object{$_.id -ceq $Step.parentStep})
            if($parent.Count -ne 1 -or $parent[0].state -notin @('VERIFIED','RECONCILED_STATE') -or !$parent[0].receiptId){throw 'PARENT'}
            if($Step.generated){$request.reference=$parent[0].receiptId}else{$request.parent=$parent[0].receiptId}
        }
        $fresh=New-ConfigReview $Credential $Company $request $Cache
        if($Step.generated -and $fresh.status -eq 'EXISTING'){return $fresh}
        if($fresh.status -ne 'READY'){throw 'DRIFT'}
        return $fresh
    }
    $fresh=New-ConfigReview $Credential $Company $request $Cache
    if((ConvertTo-Json -InputObject $fresh -Depth 20 -Compress) -cne (ConvertTo-Json -InputObject $Step.review -Depth 20 -Compress)){throw 'DRIFT'}
    return $fresh
}
function Set-BulkStatus($Plan){
    if(@($Plan.steps|Where-Object{$_.state -eq 'UNCERTAIN'}).Count){$Plan.status='HOLD'}
    elseif(@($Plan.steps|Where-Object{$_.state -in @('BLOCKED','REJECTED')}).Count){$Plan.status='STOPPED'}
    elseif(@($Plan.steps|Where-Object{$_.state -eq 'PENDING'}).Count){$Plan.status='APPROVED'}
    else{$Plan.status='COMPLETE'}
}
function Resume-BulkOwner($Credential,$Company,$RunId){
    Assert-ConfigIdentity $Credential $Company
    $guard=Open-BulkGuard $Company
    try{
        $plan=Read-BulkState $Company $RunId
        if($plan.status -notin @('COMPLETE','CANCELLED')){
            $plan | Add-Member -Force -NotePropertyName owner -NotePropertyValue ([guid]::NewGuid().ToString('N'))
            Save-BulkState $Company $plan
        }
        return $plan
    }finally{$guard.Dispose()}
}
function Invoke-BulkStep($Credential,$Company,$RunId,[switch]$Reconcile,[switch]$Cancel,[string]$Owner='',[ref]$Delta){
    $guard=Open-BulkGuard $Company
    try{
        Assert-ConfigIdentity $Credential $Company
        $plan=Read-BulkState $Company $RunId
        if([string]$plan.owner -cne $Owner){throw 'STALE_OWNER'}
        if($plan.status -in @('COMPLETE','CANCELLED')){return $plan}
        if($Cancel){
            if(@($plan.steps|Where-Object{$_.state -eq 'UNCERTAIN'}).Count){throw 'HOLD'}
            foreach($s in $plan.steps){if($s.state -eq 'PENDING'){$s.state='CANCELLED'}}
            $plan.status='CANCELLED';Save-BulkState $Company $plan;return $plan
        }
        if($Reconcile){
            $cache=@{}
            foreach($s in @($plan.steps|Where-Object{$_.state -eq 'UNCERTAIN'})){
                try{$s.receiptId=Confirm-ConfigReadback $Credential $Company $s.sentReview $s.receiptId $cache;$s.state='RECONCILED_STATE';$s.code=''}
                catch{$s.code='READBACK_UNCERTAIN'}
            }
            Set-BulkStatus $plan;Save-BulkState $Company $plan;return $plan
        }
        if($plan.status -ne 'APPROVED'){return $plan}
        $pending=@($plan.steps|Where-Object{$_.state -eq 'PENDING'})
        if(!$pending.Count){Set-BulkStatus $plan;Save-BulkState $Company $plan;return $plan}
        $phase=($pending|Measure-Object phase -Minimum).Minimum
        $wave=@($pending|Where-Object{$_.phase -eq $phase}|Select-Object -First ([int]$plan.workers))
        if($null -ne $Delta){$Delta.Value=$wave}
        $send=New-Object 'Collections.Generic.List[object]';$cache=@{}
        foreach($s in $wave){
            try{
                if($s.dependsOn){
                    $dep=@($plan.steps|Where-Object{$_.id -ceq $s.dependsOn})
                    if($dep.Count -ne 1 -or $dep[0].state -notin @('VERIFIED','RECONCILED_STATE')){throw 'PARENT'}
                }
                $fresh=Get-BulkFreshReview $Credential $Company $s $plan $cache
                if($s.generated -and $fresh.status -eq 'EXISTING'){$s.state='VERIFIED';$s.receiptId=$fresh.id;$s.code='ALREADY_ACTIVE';continue}
                $s.sentReview=$fresh;$send.Add($s)
            }catch{$s.state='BLOCKED';$s.code=Get-BulkCode $_}
        }
        if(@($wave|Where-Object{$_.state -eq 'BLOCKED'}).Count){Set-BulkStatus $plan;Save-BulkState $Company $plan;return $plan}
        if($send.Count){
            # Persist every possible send before launching ANY worker.
            foreach($s in $send){$s.state='UNCERTAIN';$s.code='INTENT'}
            $plan.status='HOLD';Save-BulkState $Company $plan
            $responses=@(Invoke-SRBulkTransport $Credential @($send|ForEach-Object{$_.sentReview}) ([int]$plan.workers))
            if($responses.Count -ne $send.Count){return $plan}
            for($i=0;$i -lt $send.Count;$i++){
                $s=$send[$i];$r=$responses[$i];$s.http=[int]$r.status;$s.receiptId=[string]$r.id
                if($s.http -in @(200,201,204)){$s.code='READBACK_PENDING'}
                elseif($s.http -in @(400,401,403,404,405,409,422,429)){$s.state='REJECTED';$s.code=Get-ConfigError $s.http}
                else{$s.code='TRANSPORT_UNCERTAIN'}
            }
            Save-BulkState $Company $plan
            Assert-ConfigIdentity $Credential $Company;$cache=@{}
            foreach($s in $send){
                if($s.state -eq 'UNCERTAIN' -and $s.http -in @(200,201,204)){
                    try{$s.receiptId=Confirm-ConfigReadback $Credential $Company $s.sentReview $s.receiptId $cache;$s.state='VERIFIED';$s.code=''}
                    catch{$s.code='READBACK_UNCERTAIN'}
                }
            }
        }
        Set-BulkStatus $plan;Save-BulkState $Company $plan;return $plan
    }finally{$guard.Dispose()}
}
