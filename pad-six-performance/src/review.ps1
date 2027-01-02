function Write-FlowActivity($Folder,[string]$Stage,[int]$Cycle=0,[int]$Row=0) {
    # Separate status from the full report. Only fixed messages and counters leave this function.
    try{
        $stageText=switch($Stage){
            'RESOLVE' {'Waiting for workbook choices in the resolution tab'}
            'APPROVAL' {'Waiting for your batch decision in Power Automate'}
            'EXECUTE' {'Approved. Checking the next operation'}
            'WRITE' {'Saving an approved record. Wait for an independent check'}
            'VERIFY' {'Reading the saved record to verify its contents'}
            'READ' {'Checking the current configuration'}
            'OUTCOME' {'Outcome recorded. Preparing the next row'}
            'CANCELLED' {'Cancelled'}
            'HALTED' {'Stopped. Check the journal before resuming'}
            'COMPLETE' {'Processing complete. Check review and verification counts'}
            default {'Preparing the next step'}
        }
        $info=if($Cycle -gt 0){' | Cycle '+$Cycle+' | Cursor '+$Row}else{''}
        $html='<!doctype html><meta charset="utf-8"><style>body{background:#171819;color:#ffda54;font:600 14px system-ui;margin:9px}</style>'+ $stageText +$info+' | '+[DateTime]::Now.ToString('HH:mm:ss')
        Write-SRAtomic (Join-Path $Folder 'activity.html') $html
    }catch{}
}
function Add-FlowTiming($Folder,[string]$Stage,$Watch,[int]$Cycle=0){
    try{Add-SRJournal $Folder @{event='STAGE_TIME';stage=$Stage;cycle=$Cycle;ms=$Watch.ElapsedMilliseconds;at=[DateTime]::UtcNow.ToString('o')}}catch{}
}
function Confirm-CategoryReview($Tick,$Disk){
    if(!$Tick.categoryRows -or $Disk.settings.mode -eq 'Analyze' -or $Disk.phase -ne 'DISCOVER' -or @($Disk.trace).Count -gt 0){return $true}
    $rows=@($Tick.categoryRows|ForEach-Object{[int]$_}|Select-Object -First 12)
    $message='Question Category must be Standard or Custom. Check question rows '+($rows -join ', ')+'. These questions cannot be created. Choose No to fix the workbook now. Choose Yes to continue planning the remaining eligible records. This does not approve writes.'
    Add-Type -AssemblyName System.Windows.Forms
    $watch=[Diagnostics.Stopwatch]::StartNew()
    $answer=[Windows.Forms.MessageBox]::Show($message,'Workbook review','YesNo','Warning','Button2')
    Add-FlowTiming $Disk.runDir 'CATEGORY_DECISION' $watch
    return ($answer -eq 'Yes')
}
