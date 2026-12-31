"""Apply the six-page performance release to the pinned, embedded runtime."""
from pathlib import Path
import base64,hashlib,io,zipfile,re
ROOT=Path(__file__).resolve().parent.parent
VERSION='v1.4.6-api4.4'
OLD='v1.4.5-api4.3-fast2'
def source(name):return (ROOT/'src'/name).read_text(encoding='utf-8').strip()
def sha(b):return hashlib.sha256(b).hexdigest()
def crlf(s):return s.replace('\r\n','\n').replace('\n','\r\n').encode('utf-8')
def one(s,a,b):
    if s.count(a)!=1:raise ValueError(('Unexpected source marker',a[:80],s.count(a)))
    return s.replace(a,b)
def between(s,a,b,body):
    i=s.index(a);j=s.index(b,i)
    return s[:i]+body+s[j:]

def library(t):
    t=between(t,'function resolveSetReferences(o,inv',' const planned=new Set(future',source('index.js')+"""
function resolveSetReferences(o,inv,future=[],audit=[]){
 const {names,labels}=questionIndex(inv.questions),errors=[],refs=new Map();
""")
    t=between(t,' const records=[...inv.questions,...(current?.questions||[])],byName',' const childUse=',""" const titles=questionIndex(inv.questions).titles;
 const resolve=(name,id)=>{
  const k=raw(name),actual=[];
  for(const q of [...(titles.get(k)||[]),...(current?.questions||[])]){
   if(q.scope==='ORG_SPECIFIC'&&raw(q.name)===k&&bound(q)&&(!id||q.id===id)&&!actual.some(x=>x.id===q.id))actual.push(q);
  }
  if(actual.length===1)return actual[0];
  const f=future.filter(q=>q.scope==='library'&&q.name===k&&!q.invalid);
  return allowMissing&&!actual.length&&f.length===1?{...f[0],id:null,canonicalId:"future:"+f[0].name}:null;
 };
""")
    t=between(t,'byTitle=new Map();\n for(const q of inv.questions.filter',' const wanted=[],titles=',"""byTitle={get:name=>(questionIndex(inv.questions).titles.get(name)||[]).filter(bound)};
""")
    t=one(t,'add(refs,title,q);',"if(!refs.has(title))refs.set(title,[]);refs.get(title).push(q);")
    t=one(t,'const catalog=new Map();for(const q of [...(op.baseline?.questions||[]),...inv.questions])if(q.id)catalog.set(q.id,q);',"""const catalog=questionIndex(inv.questions).byId,baseline=new Map((op.baseline?.questions||[]).map(q=>[q.id,q]));""")
    t=one(t,'const approved=catalog.get(id),matches=current.filter(q=>q.id===id),actual=matches.length===1?matches[0]:null;',"""const approved=catalog.get(id)||baseline.get(id),actual=fresh.get(id);""")
    anchor=" for(const id of new Set(expected.questionAssignments.map(a=>a.id))){const approved=catalog"
    t=one(t,anchor," const fresh=new Map();for(const q of current)fresh.set(q.id,fresh.has(q.id)?null:q);\n"+anchor)
    t=one(t,'const step=U.tick(frame);cache.set(frame.runId,step.frame);',"""if(frame.inventory?.questions)Object.freeze(frame.inventory.questions);
 const initial=frame.phase==='DISCOVER'&&!frame.trace?.length;
 const step=U.tick(frame);cache.set(frame.runId,step.frame);
 if(initial&&step.kind==='REQUEST'&&frame.settings.mode!=='Analyze'){
  const bad=(frame.model?.objects||[]).filter(o=>frame.settings.modules.includes(o.module)&&o.validation?.code==='CATEGORY_REVIEW');
  if(bad.length)step.categoryRows=bad.map(o=>o.source.row);
 }""")
    t=one(t,'const records=frame.inventory.questions;const i=records.findIndex','const records=frame.inventory.questions=frame.inventory.questions.slice();const i=records.findIndex')
    t=one(t,'const api={tick,compact,clear:',source('preview.js')+'\nconst api={preview,tick,compact,clear:')
    return t

def windows(t):
    t=one(t,'function Invoke-SRProcessTick([string]$TickB64,[string]$DashboardTemplate) {\n    $tick=ConvertFrom-SRB64 $TickB64;',source('receipts.ps1')+'\n'+source('review.ps1')+"""
function Invoke-SRProcessTick([string]$TickB64,[string]$DashboardTemplate,$ParsedTick=$null) {
    $tick=if($null -ne $ParsedTick){$ParsedTick}else{ConvertFrom-SRB64 $TickB64};""")
    t=one(t,'function Invoke-SRCompleteRequest([string]$FrameB64,[string]$ResponseB64) {\n    $frame=ConvertFrom-SRB64 $FrameB64;',"""function Invoke-SRCompleteRequest([string]$FrameB64,[string]$ResponseB64,$SavedFrame=$null,[bool]$Bound=$false) {
    $frame=if($null -ne $SavedFrame){$SavedFrame}else{ConvertFrom-SRB64 $FrameB64};""")
    t=one(t,'$disk.cursor -ne $frame.cursor -or $pending.nonce -ne $last.nonce',"""$disk.runId -cne $frame.runId -or $disk.workerId -cne $frame.workerId -or $disk.phase -cne $frame.phase -or $disk.contextHash -cne $frame.contextHash -or $disk.cursor -ne $frame.cursor -or $pending.nonce -cne $last.nonce""")
    t=between(t,';$last.response=$response\n    Add-SRJournal','    Save-SRCheckpoint $frame',"""
    if($null -ne $SavedFrame){
        Set-SRBrowserReceipt $frame $last $response $Bound
    }else{
        $last.response=$response
        Add-SRJournal $frame.runDir @{at=[DateTime]::UtcNow.ToString('o');event='REQUEST_RECEIPT';tag=$last.request.tag;http=$response.status;write=$last.request.write}
    }
""")
    t=one(t,"    return @{status='CONTINUE';frameB64=(ConvertTo-SRB64 (Get-SRCompact $frame))}\n    }finally", """    if($null -ne $SavedFrame){return @{status='CONTINUE';frameB64=''}}
    return @{status='CONTINUE';frameB64=(ConvertTo-SRB64 (Get-SRCompact $frame))}
    }finally""")
    t=one(t,"            return @{status='REQUEST';transport=", """            if($null -ne $ParsedTick){return @{status='REQUEST';frameB64=''}}
            return @{status='REQUEST';transport=""")
    t=one(t,"    return @{status='CONTINUE';frameB64=(ConvertTo-SRB64 (Get-SRCompact $frame));runDir=$dir}", """    if($null -ne $ParsedTick){return @{status='CONTINUE';frameB64='';runDir=$dir}}
    return @{status='CONTINUE';frameB64=(ConvertTo-SRB64 (Get-SRCompact $frame));runDir=$dir}""")
    t=one(t,'$decision=Show-SRResolution $data',"""Write-FlowActivity $dir 'RESOLVE'
                $clock=[Diagnostics.Stopwatch]::StartNew()
                $decision=Show-SRResolution $data
                Add-FlowTiming $dir 'RESOLVE_WAIT' $clock""")
    t=one(t,'            Start-Process -FilePath (Join-Path $dir',"""            Write-FlowActivity $dir 'APPROVAL'
            Start-Process -FilePath (Join-Path $dir""")
    t=one(t,"            if([Windows.Forms.MessageBox]::Show($message,'Approve actual configuration writes','YesNo') -ne 'Yes')", """            $omissions=@($frame.plan.ops|Where-Object{$_.status -eq 'READY' -and $_.module -eq 'question_sets'}|ForEach-Object{$_.object.omissions}|Where-Object{$_.category -eq 'QUESTION_SKIPPED'})
            if($omissions.Count){$message+=[Environment]::NewLine+'WARNING: '+$omissions.Count+' workbook assignments omitted. Approve only the remaining assignments shown in the plan?'}
            $clock=[Diagnostics.Stopwatch]::StartNew()
            $answer=[Windows.Forms.MessageBox]::Show($message,'Approve actual configuration writes','YesNo','Warning','Button2')
            Add-FlowTiming $dir 'APPROVAL_WAIT' $clock
            $now=[DateTime]::UtcNow.ToString('o')
            if($answer -ne 'Yes')""")
    t=one(t,"if(!$Final -and $Frame.cursor % 20 -ne 0", "if(!$Final -and $Frame.cursor -ge 10 -and $Frame.cursor % 20 -ne 0")
    t=one(t,"if($Final -or ($Frame.cursor % 20", "if($Final -or $Frame.cursor -lt 10 -or ($Frame.cursor % 20")
    t=one(t,"$settings=Convert-SRHybridSettings $j $company","$settings=Convert-SRHybridSettings $j $company\n                    Set-SRProperty $settings 'flowBuild' 'six-44'")
    t=one(t,"if($frame.runId -cne $j.resumeId", "if($frame.settings.flowBuild -cne 'six-44' -or $frame.runId -cne $j.resumeId")
    t=one(t,"$book=Read-SRWorkbook $inputPath -SkipDocuments -SelectedModules $settings.modules","""$watchBook=[Diagnostics.Stopwatch]::StartNew()
                    $book=Read-SRWorkbook $inputPath -SkipDocuments -SelectedModules $settings.modules
                    Add-FlowTiming $runDir 'WORKBOOK' $watchBook""")
    t=one(t,"function Reset-SRResumeTrace($Frame){", """function Reset-SRResumeTrace($Frame){
 if($Frame.phase -eq 'DISCOVER'){
  if(@($Frame.trace|Where-Object{$_.request.write}).Count){throw 'Unexpected write in discovery. Review the checkpoint.'}
  Set-SRProperty $Frame 'trace' @()
  return
 }
 """)
    t=one(t,"    if(!$Final -and $Frame.cursor -ge 10","""    $smallPath=Join-Path $Frame.runDir 'small-report.flag'
    if(!$Final -and $Frame.plan -and @($Frame.plan.ops).Count -le 10 -and !$Outcome){Write-SRAtomic $smallPath 'small'}
    $small=($Frame.cursor -lt 10 -and (Test-Path -LiteralPath $smallPath))
    if(!$Final -and !$small""")
    t=one(t,'if($Final -or $Frame.cursor -lt 10','if($Final -or $small')
    return t


def packets(f,build):
    n='LibraryLookupEngine_LibraryPacketJson.ps1'
    s=f[n]
    s=one(s,'$source=[IO.File]::ReadAllText',"""$cached=(!$hydrate -and $f.bridge)
if(!$cached){
$source=[IO.File]::ReadAllText""")
    s=one(s,"$last=-1;$hash='';$inline=''","}\n$last=-1;$hash='';$inline=''")
    s=one(s,"$source=$source.Replace($marker", """if(!$cached){
$source=$source.Replace($marker""")
    s=one(s,"$meta=@'", """$source+="window.__PADPlanner={build:'BUILD_ID',tick:__SRPadTick};"
}else{
 $source="function __SRPadTick(f){const x=window.__PADPlanner;if(x&&x.build==='BUILD_ID'&&window.__SRBuild==='BUILD_ID'&&window.SRBridge&&window.SRBrowser)return x.tick(f);return btoa(unescape(encodeURIComponent(JSON.stringify({kind:'NEED_CONTEXT',frame:f}))));}"
}
$meta=@'""".replace('BUILD_ID',build))
    s=one(s,"Set-Progress 'FRAME_READY'", """try{Add-SRJournal $dir @{event='FRAME_STATS';at=[DateTime]::UtcNow.ToString('o');cycle=[int]$padEngineCycle;cached=$cached;chars=$packet.Length;scriptChars=$source.Length;chunks=($last+1);prepareMs=$clockPacket.ElapsedMilliseconds}}catch{}
Set-Progress 'FRAME_READY'""")
    s=one(s,"@{status='READY';id=$id;lastIndex=", "@{status='READY';recheck=($hydrate -and [int]$padEngineCycle -gt 1 -and !($f.settings.publicApi -and @($f.settings.modules).Count -eq 1));id=$id;lastIndex=")
    f[n]=one(s,'$f=Read-Checkpoint',"$clockPacket=[Diagnostics.Stopwatch]::StartNew()\n$f=Read-Checkpoint")
    n='DispatchRequest_DispatchPacketJson.ps1'
    s=one(f[n],'$mini=@{runId=',"$mini=@{cursor=$f.cursor;phase=$f.phase;prior=(@($f.trace).Count-1);runId=")
    s=one(s,'Set-Progress \'DISPATCH_REQUEST\'',"""$display=if($pending.request.write){'WRITE'}elseif($pending.request.tag -cmatch 'verify|reconcile'){'VERIFY'}else{'READ'}
Write-FlowActivity $dir $display $padEngineCycle $f.cursor
Set-Progress 'DISPATCH_REQUEST'""")
    s=one(s,'param([string]$padRunFolder)', 'param([string]$padRunFolder,[int]$padEngineCycle=0)')
    # Cached receipt results are reused even while gzip is in progress.
    f[n]=s
    n='DispatchRequest_ControlJson.ps1'
    s=one(f[n],'$result=Invoke-SRCompleteRequest (ConvertTo-SRB64 $f) $response',"""$result=Invoke-SRCompleteRequest '' $response $f ($padResponseReady -eq 'True')""")
    s=one(s,'$f=Read-Checkpoint;',"$clockReceipt=[Diagnostics.Stopwatch]::StartNew()\n$f=Read-Checkpoint;")
    f[n]=one(s,"event='TRANSFER_STATS';", "event='TRANSFER_STATS';receiptMs=$clockReceipt.ElapsedMilliseconds;")
    n='ReportEngine_ControlJson.ps1'
    s=one(f[n],"Set-Progress 'PROCESS_TICK'", """$clockControl=[Diagnostics.Stopwatch]::StartNew()
Set-Progress 'PROCESS_TICK'""")
    s=one(s,' $b64=ConvertTo-SRB64 $tick',' # The validated object goes straight to Invoke-SRProcessTick.')
    s=one(s,"$template=[IO.File]","$template=if($tick.kind -notin @('REQUEST','NEED_CONTEXT')){[IO.File]")
    s=one(s,"if($tick.kind -eq 'NEED_CONTEXT'){","""}
if(!(Confirm-CategoryReview $tick $disk)){
 $result=@{status='CANCELLED';runDir=$dir}
 if($disk.settings.publicApi){Remove-SRPublicCredential $disk}
}elseif($tick.kind -eq 'NEED_CONTEXT'){""")
    s=one(s,"$result=Invoke-SRProcessTick $b64 $template","""$result=Invoke-SRProcessTick '' $template $tick
 if($result.status -eq 'REQUEST'){
  # The request is durable by this point. Validate the helper before using it.
  $dispatch=Get-SRVerifiedFile 'DispatchRequest_DispatchPacketJson.ps1' 'DISPATCH_SHA'
  $ready=(& $dispatch $dir ([int]$padEngineCycle))|ConvertFrom-Json
  if($ready.status -ne 'READY'){throw 'Could not prepare the saved request. Inspect the checkpoint.'}
  $result.dispatch=$ready
 }""")
    s=one(s,'Remove-OutputPacket\n$p=PacketPath',"""if($result.status -ne 'REQUEST'){
 $activity=if($result.status -in @('HALTED','CANCELLED','COMPLETE')){$result.status}elseif($result.status -ne 'CONTINUE'){'COMPLETE'}elseif($tick.kind -eq 'APPROVAL'){'EXECUTE'}else{$tick.kind}
 Write-FlowActivity $dir $activity $padEngineCycle $disk.cursor
}
if($tick.kind -ne 'APPROVAL'){Add-FlowTiming $dir 'CONTROL' $clockControl $padEngineCycle}
Remove-OutputPacket
$p=PacketPath""")
    f[n]=s
def patch(source_text):
    pattern=r"SET BundlePart TO \$'''([A-Za-z0-9+/=]+)'''"
    parts=re.findall(pattern,source_text)
    assert len(parts)==25
    archive=b''.join(map(base64.b64decode,parts))
    with zipfile.ZipFile(io.BytesIO(archive)) as z:
        old={n:z.read(n) for n in z.namelist()}
    f={n:b.decode().replace('\r\n','\n').replace(OLD,VERSION) for n,b in old.items()}
    f['windows.ps1']=windows(f['windows.ps1'])
    s=library(f['LibraryLookupEngine.js'])
    old_id=re.search(r'window.__SRBuild="([a-f0-9]{64})"',s)[1]
    build=sha((s+source('dispatch.js')).encode())
    f['LibraryLookupEngine.js']=s.replace(old_id,build)
    d=f['DispatchRequest.js']
    filt=d[d.index("if(response.status===200&&request.method"):d.index('return JSON.stringify({pending:response.status')]
    f['DispatchRequest.js']=d[:d.index("const f=decode('__SR_FRAME_PACKET__')")]+source('dispatch.js').replace('/*FILTER*/',filt).replace('BUILD_ID',build)+'\n}\n'
    packets(f,build)
    d=f['dashboard.html']
    d=one(d,'<div id="context"', '<iframe title="Latest recorded activity" sandbox src="activity.html" style="border:0;width:100%;height:50px"></iframe><div id="context"')
    d=d.replace("'Completed'","'Processed'").replace("['Total',total]","['Total',total],['Pending',total-done],['Needs review',count('REVIEW_REQUIRED')],['Verified inactive sets',rows.filter(x=>x.module==='question_sets'&&success.has(x.status)&&(x.activationStatus==='INACTIVE'||x.details?.activationStatus==='INACTIVE')).length]")
    f['dashboard.html']=d
    d=f['operation-selector.html'].replace('<h1>Configuration run</h1>','<h1>Configuration run</h1><p class="hint">Six subflows · API 4.4 · Grouped reads</p>')
    f['operation-selector.html']=d.replace('</style>', '.item .type{display:block;margin-top:5px;font-size:11px;letter-spacing:.35px}.item span{min-width:0;overflow-wrap:anywhere}</style>',1)
    out={}
    s=source_text.replace(OLD,VERSION)
    for n in ['windows.ps1','dashboard.html','LibraryLookupEngine.js','DispatchRequest.js','operation-selector.html','DispatchRequest_DispatchPacketJson.ps1']+[k for k in f if k.endswith('.ps1') and k not in ('windows.ps1','DispatchRequest_DispatchPacketJson.ps1')]:
        b=crlf(f[n])
        out[n]=b
        s=s.replace(sha(old[n]),sha(b))
        for k in f:
            f[k]=f[k].replace(sha(old[n]),sha(b))
        if n=='DispatchRequest_DispatchPacketJson.ps1':
            f['ReportEngine_ControlJson.ps1']=f['ReportEngine_ControlJson.ps1'].replace('DISPATCH_SHA',sha(b))
    assert len(out)==len(f)==14 and all(sha(v) in s for v in out.values())
    buf=io.BytesIO()
    with zipfile.ZipFile(buf,'w') as z:
        for name in sorted(out):
            info=zipfile.ZipInfo(name);info.create_system=3
            z.writestr(info,out[name],compress_type=zipfile.ZIP_DEFLATED,compresslevel=9)
    payload=buf.getvalue()
    s=s.replace(sha(archive),sha(payload))
    # Preserve the original subflow boundaries. Remove dispatch preparation from PAD
    # and use the validated result already returned by ReportEngine.
    s=between(s,'        SET DispatchPacketJson TO ', '        SET PendingNonce TO ', "        SET DispatchPacket TO Control['dispatch']\n")
    s=one(s,"    SET LibraryTransferId TO LibraryPacket['id']","""    IF LibraryPacket['recheck'] = True THEN
        WebAutomation.ExecuteJavascript BrowserInstance: Browser Javascript: VerifyBrowser Result=> GuardResult
        IF GuardResult <> $'''READY''' THEN
            EXIT Code: 1 ErrorMessage: $'''Browser target changed. Check the Settings tab before resuming.'''
        END
    END
    SET LibraryTransferId TO LibraryPacket['id']""")
    chunk=s[s.index('    SET BundleOffset TO 0'):s.index('    SET BundleOffset TO 5400')]
    blocks=[chunk.replace('Offset TO 0','Offset TO '+str(i)).replace(parts[0],base64.b64encode(payload[i:i+5400]).decode()) for i in range(0,len(payload),5400)]
    if len(blocks)!=26:raise ValueError(('Review package size and subflow boundaries',len(payload),len(blocks)))
    s=between(s,'    SET BundleOffset TO 0',"    SET BundlePart TO $"+chr(39)*6,''.join(blocks))
    return s

