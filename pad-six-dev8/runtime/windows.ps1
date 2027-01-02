# Shared Windows PowerShell 5.1 functions. No Python, Node, hosted service or AI runtime.
$ErrorActionPreference = 'Stop'
$script:SRCheckpointMs=0
function ConvertTo-SRB64($Value) { [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $Value -Depth 100 -Compress))) }
function ConvertFrom-SRB64([string]$Value) { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Value)) | ConvertFrom-Json }
function ConvertTo-SRUtc($Value){if($Value -is [DateTime]){return $Value.ToUniversalTime()};if($Value -is [DateTimeOffset]){return $Value.UtcDateTime};return [DateTimeOffset]::Parse([string]$Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal).UtcDateTime}
function Write-SRAtomic([string]$Path,[string]$Text) {
    $temp=$Path+'.'+[Guid]::NewGuid().ToString('N')+'.tmp'
    try { [IO.File]::WriteAllText($temp,$Text,(New-Object Text.UTF8Encoding($false))); if([IO.File]::Exists($Path)){[IO.File]::Replace($temp,$Path,[System.Management.Automation.Language.NullString]::Value)}else{[IO.File]::Move($temp,$Path)} }
    finally { if([IO.File]::Exists($temp)){[IO.File]::Delete($temp)} }
}
function Update-SRPerformance($dir,$event){
 if($event.event -notin @('WORKBOOK_READ','TICK_TIMING','TRANSFER_STATS','FRAME_TIMING','REPORT_TIMING','REQUEST_RECEIPT','API_TIMING','BATCH_APPROVED','RESOLUTION_WAIT')){return}
 if($event.event -eq 'REQUEST_RECEIPT' -and $null -eq $event.elapsedMs){return}
 $path=Join-Path $dir 'performance.json'
 $values=@{}
 if([IO.File]::Exists($path)){
  foreach($x in (ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($path))).rows){$values[$x.name]=$x}
 }
 $samples=@{}
 $tag=([string]$event.tag).Split(':')[0]
 if($tag -cnotmatch '^[a-zA-Z0-9_.-]{1,62}$'){$tag='request'}
 switch($event.event){
  'TICK_TIMING' {if($null -ne $event.bridgeMs){$samples['PAD handoff and encoding']=$event.bridgeMs};$samples['Browser cycle']=$event.browserMs;$samples['Plan handler']=$event.handlerMs;$samples['Checkpoint']=$event.checkpointMs}
  'TRANSFER_STATS' {$samples['Dispatch / '+$tag]=$event.elapsedMs;$samples['Checkpoint']=$event.checkpointMs}
  'WORKBOOK_READ' {$samples['Parse workbook']=$event.workbookMs}
  'FRAME_TIMING' {$samples['Prepare packet']=$event.elapsedMs}
  'REPORT_TIMING' {$samples['Render report']=$event.elapsedMs}
  'REQUEST_RECEIPT' {if($null -ne $event.elapsedMs){$samples['Read / '+$tag]=$event.elapsedMs}}
  'API_TIMING' {$samples['API / '+$tag]=$event.elapsedMs}
  'BATCH_APPROVED' {$samples['Wait for approval']=$event.waitMs}
  'RESOLUTION_WAIT' {$samples['Wait for choices']=$event.elapsedMs}
  default {return}
 }
 if(!$samples.Count){return}
 foreach($k in $samples.Keys){
  if(!$values[$k]){$values[$k]=[pscustomobject]@{name=$k;calls=0;totalMs=0L;peakMs=0L}}
  $v=$values[$k];$v.calls++
  $ms=[Math]::Max(0L,[long]$samples[$k]);$v.totalMs+=$ms
  if($ms -gt $v.peakMs){$v.peakMs=$ms}
 }
 $rows=@($values.Values|Sort-Object totalMs -Descending)
 $at=[datetime]::UtcNow.ToString('HH:mm:ss')
 Write-SRAtomic $path (ConvertTo-Json -InputObject @{rows=$rows;updatedUtc=$at} -Depth 5 -Compress)
 $html='<!doctype html><meta charset="utf-8"><meta http-equiv="refresh" content="4"><style>body{background:#191b20;color:#eee;font:14px system-ui;margin:14px}strong{color:#ffcf22}table{margin-top:8px;width:100%;font:inherit;border-collapse:collapse}td,th{padding:4px;text-align:right;border-bottom:1px solid #383a40}td:first-child,th:first-child{text-align:left}</style><strong>Operation timings</strong> &nbsp; '+$at+' UTC &nbsp; / &nbsp; Longest totals first. Timings overlap.<table><tr><th>Operation</th><th>Calls</th><th>Total ms</th><th>Peak ms</th></tr>'
 foreach($v in $rows){$html+='<tr><td>'+[Net.WebUtility]::HtmlEncode($v.name)+'</td><td>'+[long]$v.calls+'</td><td>'+[long]$v.totalMs+'</td><td>'+[long]$v.peakMs+'</td></tr>'}
 Write-SRAtomic (Join-Path $dir 'timing.html') ($html+'</table>')
}
function Add-SRJournal([string]$Directory,$Event) {
    $line=(ConvertTo-Json -InputObject $Event -Depth 100 -Compress)+[Environment]::NewLine
    $bytes=[Text.Encoding]::UTF8.GetBytes($line)
    $stream=New-Object IO.FileStream((Join-Path $Directory 'journal.jsonl'),[IO.FileMode]::Append,[IO.FileAccess]::Write,[IO.FileShare]::Read,4096,[IO.FileOptions]::WriteThrough)
    try{$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}finally{$stream.Dispose()}
    try{Update-SRPerformance $Directory $Event}catch{}
}
function Set-SRProperty($Object,[string]$Name,$Value){if($Object -is [Collections.IDictionary]){$Object[$Name]=$Value}else{$Object|Add-Member -NotePropertyName $Name -NotePropertyValue $Value -Force}}
function Save-SRContext($Frame){$text=ConvertTo-Json -InputObject $Frame -Depth 100 -Compress;$hash=([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($text)))).Replace('-','');$file=Join-Path $Frame.runDir ('context-'+$hash+'.json');if(![IO.File]::Exists($file)){Write-SRAtomic $file $text};Set-SRProperty $Frame 'contextFile' $file;Set-SRProperty $Frame 'contextHash' $hash}
function Get-SRCompact($Frame){$out=[ordered]@{bridge=$true};foreach($name in @('version','runId','runDir','phase','settings','cursor','trace','reconcile','approvedFingerprint','startedAt','objectStartedAt','contextFile','contextHash','workerId','resumeConfirmedStop','objectKey','deferredWorkbook','followup')){if($null -ne $Frame.$name){$out[$name]=$Frame.$name}};if($Frame.plan -and $Frame.cursor -lt @($Frame.plan.ops).Count){$out.objectKey=$Frame.plan.ops[$Frame.cursor].key};return $out}
# Store only large trace entries separately. Publish immutable payloads before committing the head.
function Read-SRHead([string]$Path){
 $head=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($Path)) -ErrorAction Stop
 if($head.traceLayout -eq 'segments-v1'){
  $items=New-Object Collections.Generic.List[object]
  foreach($ref in $head.trace){
   if(!$ref.segment){$items.Add($ref);continue}
   if($ref.segment -cnotmatch '^[0-9a-f]{64}$'){throw 'Invalid checkpoint reference.'}
   $data=[IO.File]::ReadAllText((Join-Path ([IO.Path]::GetDirectoryName($Path)) ('trace-'+$ref.segment+'.json')))
   if((Get-BulkTextDigest $data) -cne $ref.segment){throw 'Checkpoint segment digest mismatch. Stop before dispatch.'}
   $row=ConvertFrom-Json -InputObject $data -ErrorAction Stop
   if($row.run -cne $head.runId -or $row.position -ne $items.Count -or $row.cursor -ne $head.cursor -or $row.item.nonce -cne $ref.nonce -or !$row.item.request){throw 'Checkpoint trace identity mismatch.'}
   $items.Add($row.item)
  }
  $head.trace=$items.ToArray()
  $head.PSObject.Properties.Remove('traceLayout')
 }elseif($head.traceLayout){throw 'Unsupported checkpoint format.'}
 return $head
}
function Save-SRCheckpoint($Frame){
 $saveClock=[Diagnostics.Stopwatch]::StartNew()
 if(!$Frame.contextFile){Save-SRContext $Frame}
 $head=Get-SRCompact $Frame
 $items=New-Object Collections.Generic.List[object]
 foreach($item in $head.trace){
  $data=ConvertTo-Json -InputObject ([ordered]@{run=$head.runId;cursor=$head.cursor;position=$items.Count;item=$item}) -Depth 100 -Compress
  if($data.Length -ge 8192 -and $item.request){
   $hash=Get-BulkTextDigest $data
   $blob=Join-Path $Frame.runDir ('trace-'+$hash+'.json')
   if(![IO.File]::Exists($blob)){Write-SRAtomic $blob $data}
   elseif((Get-FileHash -LiteralPath $blob -Algorithm SHA256).Hash -ne $hash){throw 'Existing trace segment is damaged.'}
   $items.Add(@{segment=$hash;nonce=$item.nonce})
   $head['traceLayout']='segments-v1'
  }else{$items.Add($item)}
 }
 if($head.traceLayout){$head.trace=$items.ToArray()}
 Write-SRAtomic (Join-Path $Frame.runDir 'checkpoint.json') (ConvertTo-Json -InputObject $head -Depth 100 -Compress)
 $script:SRCheckpointMs+=$saveClock.ElapsedMilliseconds
}

function Expand-SRContext($Frame){
    if(!$Frame.bridge){return $Frame};if(!$Frame.contextFile -or (Get-FileHash -LiteralPath $Frame.contextFile -Algorithm SHA256).Hash -ne $Frame.contextHash){throw 'Immutable execution context hash differs. Replan; no write.'}
    $full=Get-Content -LiteralPath $Frame.contextFile -Raw -Encoding UTF8|ConvertFrom-Json
    foreach($p in $Frame.PSObject.Properties){if($p.Name -ne 'bridge'){Set-SRProperty $full $p.Name $p.Value}}
    $verified=Join-Path $Frame.runDir 'verified-questions.jsonl';if((Test-Path -LiteralPath $verified) -and $full.inventory){$byId=@{};foreach($q in $full.inventory.questions){$byId[$q.id]=$q};foreach($line in Get-Content -LiteralPath $verified){if($line.Trim()){$q=$line|ConvertFrom-Json;$byId[$q.id]=$q}};$full.inventory.questions=@($byId.Values)}
    $journal=Join-Path $Frame.runDir 'journal.jsonl';if((Test-Path -LiteralPath $journal) -and $full.inventory){$map=@{};foreach($q in $full.inventory.questions){$map[$q.id]=$q};foreach($line in Get-Content -LiteralPath $journal){if(!$line.Trim()){continue};$event=$line|ConvertFrom-Json;if($event.event -eq 'OUTCOME' -and $event.outcome.record -and $event.outcome.status -in @('CREATED_VERIFIED','UPDATED_VERIFIED','RECONCILED_VERIFIED') -and $event.outcome.module -in @('screening_questions','job_specific_questions')){$map[$event.outcome.record.id]=$event.outcome.record}};$full.inventory.questions=@($map.Values)}
    return $full
}
function Read-SRXml($Zip,[string]$Part) {
    $entry=$Zip.GetEntry($Part);if(!$entry){throw "Missing workbook XML part: $Part"}
    $stream=$entry.Open();$reader=$null
    try{$settings=New-Object Xml.XmlReaderSettings;$settings.DtdProcessing=[Xml.DtdProcessing]::Prohibit;$settings.XmlResolver=$null;$settings.MaxCharactersInDocument=67108864;$reader=[Xml.XmlReader]::Create($stream,$settings);$doc=New-Object Xml.XmlDocument;$doc.XmlResolver=$null;$doc.Load($reader);return ,$doc}
    finally{if($reader){$reader.Dispose()};$stream.Dispose()}
}
function Get-SRRichStrike($Node){
    $runs=$Node.SelectNodes("./*[local-name()='r'] | ./*[local-name()='is']/*[local-name()='r']")
    if(!$runs.Count){return 'style'}
    $seen=$false
    foreach($run in $runs){
        if(!(Get-SRText $run).Trim()){continue}
        $flag=$run.SelectSingleNode("./*[local-name()='rPr']/*[local-name()='strike']")
        if(!$flag -or $flag.GetAttribute('val') -in @('0','false','off')){return 'keep'}
        $seen=$true
    }
    if($seen){return 'strike'}
    return 'keep'
}
function Get-SRText($Node) { (@($Node.SelectNodes(".//*[local-name()='t' and not(ancestor::*[local-name()='rPh'])]"))|ForEach-Object{$_.InnerText}) -join '' }
function Resolve-SRFill($Fill,$Theme,[bool]$Conditional) {
    $result=@{rgb=$null;source='none';effectiveKnown=(!$Conditional)}
    if(!$Fill){return $result};[xml]$xml=$Fill;$pattern=$xml.SelectSingleNode("//*[local-name()='patternFill']")
    if(!$pattern -or $pattern.GetAttribute('patternType') -ne 'solid'){return $result}
    $color=$pattern.SelectSingleNode("./*[local-name()='fgColor']");if(!$color){return $result};$rgb=''
    if($color.HasAttribute('rgb')){$rgb=$color.GetAttribute('rgb');$result.source='direct'}
    elseif($color.HasAttribute('indexed')){$index=[int]$color.GetAttribute('indexed');$palette=@('000000','FFFFFF','FF0000','00FF00','0000FF','FFFF00','FF00FF','00FFFF','000000','FFFFFF');if($index -lt $palette.Count){$rgb=$palette[$index]};$result.source='indexed'}
    elseif($color.HasAttribute('theme')){$index=[int]$color.GetAttribute('theme');if($index -lt $Theme.Count){$rgb=$Theme[$index]};$result.source='theme'}
    if($rgb.Length -eq 8){$rgb=$rgb.Substring(2)}
    if($rgb -match '^[a-fA-F0-9]{6}$'){
        $tint=0.0;if($color.HasAttribute('tint')){$tint=[double]::Parse($color.GetAttribute('tint'),[Globalization.CultureInfo]::InvariantCulture)}
        $channels=@();for($i=0;$i -lt 6;$i+=2){$n=[Convert]::ToInt32($rgb.Substring($i,2),16);$v=if($tint -lt 0){$n*(1+$tint)}else{$n*(1-$tint)+255*$tint};$channels+=([Math]::Max(0,[Math]::Min(255,[Math]::Round($v)))).ToString('X2')}
        $result.rgb=$channels -join ''
    }else{$result.effectiveKnown=$false}
    return $result
}
function Test-SRSelectedWorksheet([string]$Name,[string[]]$Modules){
    $n=$Name.ToLowerInvariant() -replace '[^a-z0-9]',''
    $known=@{
        screeningquestions='screening_questions';screeningquestionlibrary='screening_questions'
        jobspecificquestions='job_specific_questions';screeningquestionsets='question_sets';questionsets='question_sets'
        jobspecificquestionsets='job_specific_sets';jobspecificsets='job_specific_sets'
        accessgroups='access_groups';offertemplates='offer_templates';applicationfields='application_fields';communicationtemplates='communication_templates'
    }
    if($n -in @('instructions','apibulk')){return $false}
    if($Modules.Count -gt 0 -and @($Modules|Where-Object{$_ -notin @('screening_questions','question_sets','job_specific_questions','job_specific_sets','communication_templates','access_groups')}).Count -eq 0){
        if($n -eq 'languagetranslations' -and $Modules -notcontains 'communication_templates'){return $false}
        if($n -in @('agencymanagement','mastercontracts','jobtemplates','jobapprovals','integrationhub')){return $false}
    }
    if(!$known.ContainsKey($n)){return $true} # unknown and dependency sheets may contain mixed tables
    if($Modules -contains $known[$n]){return $true}
    if($known[$n] -eq 'screening_questions' -and $Modules -contains 'question_sets'){return $true}
    if($known[$n] -eq 'job_specific_questions' -and $Modules -contains 'job_specific_sets'){return $true}
    return $false
}
function Read-SRWorkbook([string]$WorkbookPath,[switch]$SkipDocuments,[scriptblock]$OnProgress,[int]$MaxSeconds=180,[string[]]$SelectedModules=@(),[string]$ExactSheet='',[switch]$QuestionSheetsOnly) {
    $progressState=@{rows=0};$progress={param($Stage,$Sheet,$Row,$Done,$Total) if($watch.Elapsed.TotalSeconds -gt $MaxSeconds){throw 'Workbook processing exceeded its 180-second boundary. Split very large sheets or inspect the workbook; no write occurred.'};if($OnProgress){& $OnProgress $Stage $Sheet $Row $Done $Total}}
    $watch=[Diagnostics.Stopwatch]::StartNew()
    if(!(Test-Path -LiteralPath $WorkbookPath -PathType Leaf)){throw 'Select a saved local workbook.'}
    if([IO.Path]::GetExtension($WorkbookPath) -notin @('.xlsx','.xlsm')){throw 'Only XLSX and XLSM files are supported.'}
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    & $progress 'Opening workbook' '' 0 0 0
    $zip=[IO.Compression.ZipFile]::OpenRead($WorkbookPath)
    try{
        $expanded=($zip.Entries|Measure-Object Length -Sum).Sum;$fillCache=@{};$parts=New-Object 'System.Collections.Generic.HashSet[string]';foreach($entry in $zip.Entries){if(!$parts.Add($entry.FullName)){throw 'Workbook contains duplicate archive parts.'}}
        if($expanded -gt 268435456){throw 'Workbook expanded XML exceeds the 256 MB processing safety boundary.'}
        $wb=Read-SRXml $zip 'xl/workbook.xml';$date1904=$false;$wbPr=$wb.SelectSingleNode("//*[local-name()='workbookPr']");if($wbPr){$date1904=$wbPr.GetAttribute('date1904') -in @('1','true')};$rels=Read-SRXml $zip 'xl/_rels/workbook.xml.rels';$targets=@{}
        foreach($r in $rels.SelectNodes("//*[local-name()='Relationship']")){if($r.GetAttribute('TargetMode') -ne 'External'){$targets[$r.GetAttribute('Id')]=$r.GetAttribute('Target')}}
        $shared=New-Object 'System.Collections.Generic.List[string]'
        $richStrings=@{}
        if($zip.GetEntry('xl/sharedStrings.xml')){foreach($s in (Read-SRXml $zip 'xl/sharedStrings.xml').SelectNodes("//*[local-name()='si']")){if($s.FirstChild.LocalName -eq 'r'){$richStrings[$shared.Count]=Get-SRRichStrike $s};$shared.Add((Get-SRText $s))}}
        $strikes=@();$fills=@();$xfs=@();$formats=@{};$theme=@()
        if($zip.GetEntry('xl/theme/theme1.xml')){foreach($c in (Read-SRXml $zip 'xl/theme/theme1.xml').SelectNodes("//*[local-name()='clrScheme']/*")){$n=$c.FirstChild;$theme+=if($n.HasAttribute('lastClr')){$n.GetAttribute('lastClr')}else{$n.GetAttribute('val')}}}
        if($zip.GetEntry('xl/styles.xml')){
            $styles=Read-SRXml $zip 'xl/styles.xml'
            foreach($font in $styles.SelectNodes("//*[local-name()='fonts']/*")){
                $strike=$font.SelectSingleNode("./*[local-name()='strike']")
                $strikes+=($null -ne $strike -and $strike.GetAttribute('val') -notin @('0','false','off'))
            }
            foreach($f in $styles.SelectNodes("//*[local-name()='fills']/*")){$fills+= $f.OuterXml}
            foreach($f in $styles.SelectNodes("//*[local-name()='cellXfs']/*")){$xfs+= @{strike=($f.GetAttribute('applyFont') -ne '0' -and $strikes[[int]$f.GetAttribute('fontId')] -eq $true);fillId=[int]$f.GetAttribute('fillId');numFmtId=[int]$f.GetAttribute('numFmtId') }}
            foreach($f in $styles.SelectNodes("//*[local-name()='numFmts']/*")){$formats[[int]$f.GetAttribute('numFmtId')]=$f.GetAttribute('formatCode')}
        }
        $sheets=New-Object 'System.Collections.Generic.List[object]'
        foreach($sh in $wb.SelectNodes("//*[local-name()='sheets']/*[local-name()='sheet']")){
            $name=$sh.GetAttribute('name')
            if($ExactSheet -and $name -cne $ExactSheet){continue}
            if($QuestionSheetsOnly -and ($name.ToLowerInvariant() -replace '[^a-z0-9]','') -notin @('screeningquestions','jobspecificquestions','screeningquestionsets')){continue}
            if($SelectedModules.Count -gt 0 -and !(Test-SRSelectedWorksheet $name $SelectedModules)){continue}
            & $progress 'Reading worksheet' $name 0 0 0;$state=$sh.GetAttribute('state');if(!$state){$state='visible'}
            $id=($sh.Attributes|Where-Object{$_.LocalName -eq 'id'}|Select-Object -First 1).Value
            $target=$targets[$id];if(!$target){throw 'Workbook worksheet relationship is missing.'}
            $part=([Uri]::new([Uri]'https://local.invalid/xl/workbook.xml',$target)).AbsolutePath.TrimStart('/')
            if($part -notmatch '^xl/worksheets/'){continue}
            if($state -ne 'visible'){$sheets.Add(@{name=$name;state=$state;rows=@();merges=@()});continue}
            $doc=Read-SRXml $zip $part;$columns=@($doc.SelectNodes("//*[local-name()='cols']/*"));$hasConditional=($doc.SelectNodes("//*[local-name()='conditionalFormatting']").Count -gt 0);$rows=New-Object 'System.Collections.Generic.List[object]'
            $rowNodes=$doc.SelectNodes("//*[local-name()='sheetData']/*[local-name()='row']");$sheetRows=0
            foreach($row in $rowNodes){
                if($sheetRows % 200 -eq 0){& $progress 'Reading rows' $name ([int]$row.GetAttribute('r')) $sheetRows $rowNodes.Count};$sheetRows++;$progressState.rows++
                $cells=[ordered]@{}
                foreach($c in $row.SelectNodes("./*[local-name()='c']")){
                    $ref=$c.GetAttribute('r');if($ref -notmatch '^([A-Z]+)[0-9]+$'){throw 'Invalid cell reference.'};$col=$Matches[1]
                    $rich='style';$t=$c.GetAttribute('t');$node=$c.SelectSingleNode("./*[local-name()='v']");$value=if($node){$node.InnerText}else{''};$original=$value
                    if($t -eq 's' -and $value -ne ''){if([int]$value -ge $shared.Count){throw 'Shared string index is invalid.'};if($richStrings.ContainsKey([int]$value)){$rich=$richStrings[[int]$value]};$value=$shared[[int]$value];$original=$value}
                    elseif($t -eq 'inlineStr'){$rich=Get-SRRichStrike $c;$value=Get-SRText $c;$original=$value}
                    elseif($t -eq 'b'){$value=($value -eq '1');$original=$value}
                    $style=0;if($c.HasAttribute('s')){$style=[int]$c.GetAttribute('s')}elseif($row.HasAttribute('s')){$style=[int]$row.GetAttribute('s')}else{foreach($column in $columns){ $letters=$col.ToCharArray();$ci=0;foreach($ch in $letters){$ci=$ci*26+[int]$ch-64};if($ci -ge [int]$column.GetAttribute('min') -and $ci -le [int]$column.GetAttribute('max') -and $column.HasAttribute('style')){$style=[int]$column.GetAttribute('style')}}}
                    $fill='';$numberFormat=''
                    if($style -lt $xfs.Count){$xf=$xfs[$style];if($xf.fillId -lt $fills.Count){$fill=$fills[$xf.fillId]};$numberFormat=$formats[$xf.numFmtId]}
                    if((!$t -or $t -eq 'n') -and $value -match '^\d+$' -and $numberFormat -match '^0+$'){$value=$value.PadLeft($numberFormat.Length,'0')}
                    $formula=$c.SelectSingleNode("./*[local-name()='f']")
                    $conditional=$hasConditional
                    $dateValue=$null;if((!$t -or $t -eq 'n') -and $original -and (($style -lt $xfs.Count -and $xfs[$style].numFmtId -in @(14,15,16,17,18,19,20,21,22,45,46,47)) -or $numberFormat -match '(?i)[yd]')){try{$serial=[double]::Parse($original,[Globalization.CultureInfo]::InvariantCulture);if($date1904){$serial+=1462};$dateValue=[DateTime]::FromOADate($serial).ToString('o')}catch{}}
                    $fillKey=[string]$style+'|'+[string]$conditional;if(!$fillCache.ContainsKey($fillKey)){$fillCache[$fillKey]=Resolve-SRFill $fill $theme $conditional}
                    $cells[$col]=@{strike=($rich -eq 'strike' -or ($rich -eq 'style' -and $style -lt $xfs.Count -and $xfs[$style].strike));value=$value;raw=$original;type=$t;style=$style;fill=$fill;fillInfo=$fillCache[$fillKey];numberFormat=$numberFormat;dateValue=$dateValue;formula=if($formula){$formula.InnerText}else{$null};cachedResultAvailable=($null -ne $node);precisionRisk=((!$t -or $t -eq 'n') -and $original -match '(?i)e[+-]?\d|^\d{16,}$')}
                }
                $rows.Add(@{r=[int]$row.GetAttribute('r');hidden=($row.GetAttribute('hidden') -eq '1');cells=$cells})
            }
            $merges=@($doc.SelectNodes("//*[local-name()='mergeCells']/*")|ForEach-Object{$_.GetAttribute('ref')})
            $sheets.Add(@{name=$name;state=$state;rows=$rows.ToArray();merges=$merges;conditionalFormattingPresent=($doc.SelectNodes("//*[local-name()='conditionalFormatting']").Count -gt 0)})
        }
    }finally{$zip.Dispose()}
    if($QuestionSheetsOnly){
        $names=@($sheets|Where-Object state -eq 'visible'|ForEach-Object {$_.name.ToLowerInvariant() -replace '[^a-z0-9]',''})
        $keyMap=@{screening_questions='screeningquestions';job_specific_questions='jobspecificquestions';question_sets='screeningquestionsets'}
        foreach($m in $SelectedModules){
            if(!$keyMap[$m] -or @($names|Where-Object {$_ -eq $keyMap[$m]}).Count -ne 1){throw "Question tabs only requires one visible standard worksheet for $m. Clear this option to use the full workbook."}
        }
    }
    $fileHash=(Get-FileHash -LiteralPath $WorkbookPath -Algorithm SHA256).Hash.ToLowerInvariant();$watch.Stop()
    $book=@{path=$WorkbookPath;fingerprint=$fileHash;sheets=$sheets.ToArray();parseMilliseconds=$watch.Elapsed.TotalMilliseconds;macrosExecuted=$false};$book.documents=if($SkipDocuments){@()}else{Get-SRWorkbookDocuments $book};& $progress 'Workbook ready' '' 0 $progressState.rows $progressState.rows;return $book
}
function Test-SROfferDocument([string]$RequestedPath,[string]$WorkbookDirectory) {
    $result=@{requestedPath=$RequestedPath;status='INVALID';reason='';validationBoundary='Local file structure only; vendor merge-token/availability/language validation NOT_RUN'}
    try {
        if(!$RequestedPath.Trim() -or $RequestedPath -match '^[a-z]+://' -or $RequestedPath.StartsWith('\\')){throw 'Use a local document path; URLs and network paths are not accepted.'}
        $path=if([IO.Path]::IsPathRooted($RequestedPath)){[IO.Path]::GetFullPath($RequestedPath)}else{[IO.Path]::GetFullPath((Join-Path $WorkbookDirectory $RequestedPath))}
        $file=Get-Item -LiteralPath $path -ErrorAction Stop
        if($file.PSIsContainer -or $file.Length -eq 0 -or $file.Length -gt 2MB){throw 'Select a nonempty local document at most 2 MiB, following the SAP Academy template size limit.'}
        $extension=$file.Extension.ToLowerInvariant();if($extension -notin @('.doc','.docx','.odt')){throw 'Only DOC, DOCX and ODT template documents are recognized.'}
        $stream=[IO.File]::OpenRead($path);try{$signature=New-Object byte[] 8;[void]$stream.Read($signature,0,8)}finally{$stream.Dispose()}
        if($extension -eq '.doc'){
            if(([BitConverter]::ToString($signature)) -ne 'D0-CF-11-E0-A1-B1-1A-E1'){throw 'DOC does not have the expected OLE container signature.'}
            $result.structure='OLE signature precheck; Word binary content and merge tokens unverified';throw 'DOC binary Word structure requires manual validation; use a reviewed DOCX or ODT for automatic local structural checks.'
        } else {
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            $archive=[IO.Compression.ZipFile]::OpenRead($path)
            try {
                $total=[long]0;$names=New-Object 'System.Collections.Generic.HashSet[string]'
                foreach($entry in $archive.Entries){$total+=$entry.Length;if(!$names.Add($entry.FullName) -or $entry.Length -gt 50MB -or $total -gt 200MB -or $entry.FullName -match '(^/|(^|/)\.\.(/|$)|vbaProject\.bin$|word/embeddings/|Object[0-9]+(/|$))'){throw 'Unsafe, duplicated, oversized or macro-enabled archive parts.'}}
                if($extension -eq '.docx'){
                    if(!$archive.GetEntry('[Content_Types].xml')){throw 'DOCX content-type metadata is missing.'}
                    $doc=Read-SRXml $archive 'word/document.xml'
                    if($doc.DocumentElement.LocalName -ne 'document' -or $doc.DocumentElement.NamespaceURI -ne 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'){throw 'DOCX document root is invalid.'}
                    $result.mergeTokens=@([regex]::Matches($doc.DocumentElement.InnerText,'<<([^<>]+)>>')|ForEach-Object{$_.Groups[1].Value}|Select-Object -Unique);$result.structure='DOCX package and document XML parsed; merge-token meaning unverified'
                } else {
                    $entry=$archive.GetEntry('mimetype');if(!$entry){throw 'ODT mimetype is missing.'};$reader=New-Object IO.StreamReader($entry.Open());try{$mime=$reader.ReadToEnd()}finally{$reader.Dispose()}
                    if($mime -ne 'application/vnd.oasis.opendocument.text'){throw 'ODT mimetype is invalid.'}
                    $doc=Read-SRXml $archive 'content.xml';if($doc.DocumentElement.NamespaceURI -ne 'urn:oasis:names:tc:opendocument:xmlns:office:1.0'){throw 'ODT content root is invalid.'};$result.mergeTokens=@([regex]::Matches($doc.DocumentElement.InnerText,'<<([^<>]+)>>')|ForEach-Object{$_.Groups[1].Value}|Select-Object -Unique);$result.structure='ODT package and content XML parsed; merge-token meaning unverified'
                }
            } finally {$archive.Dispose()}
        }
        $result.status='VALID';$result.fileName=$file.Name;$result.extension=$extension;$result.bytes=$file.Length;$result.sha256=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
    } catch {$result.reason=$_.Exception.Message}
    return $result
}
function Get-SRWorkbookDocuments($Book) {
    $paths=New-Object 'System.Collections.Generic.HashSet[string]'
    foreach($sheet in $Book.sheets){if($sheet.state -ne 'visible'){continue};$column=$null
        foreach($row in $sheet.rows){$new=$null;foreach($c in $row.cells.Keys){$name=([string]$row.cells[$c].value).Normalize([Text.NormalizationForm]::FormKC).ToLowerInvariant() -replace '[^\p{L}\p{Nd}]','';if($name -in @('documentpath','filepath')){$new=$c}}
            if($new){$column=$new;continue};if($column -and $row.cells.Contains($column)){$cell=$row.cells[$column];$value=[string]$cell.value;if($value.Trim() -and !$cell.formula -and $cell.type -ne 'e'){[void]$paths.Add($value)}}
        }
    }
    $results=@();foreach($path in $paths){$results+=Test-SROfferDocument $path ([IO.Path]::GetDirectoryName($Book.path))};return ,$results
}

function Get-SRDetectedModules($Book) {
    $detected=New-Object 'System.Collections.Generic.HashSet[string]'
    foreach($sheet in $Book.sheets){if($sheet.state -ne 'visible'){continue};$previous=@{};foreach($row in $sheet.rows){
        $headers=@($row.cells.Values|ForEach-Object{([string]$_.value).Normalize([Text.NormalizationForm]::FormKC).ToLowerInvariant() -replace '[^\p{L}\p{Nd}]',''})
        foreach($column in $row.cells.Keys){if($previous.Contains($column)){$headers+=(([string]$previous[$column].value+' '+[string]$row.cells[$column].value).Normalize([Text.NormalizationForm]::FormKC).ToLowerInvariant() -replace '[^\p{L}\p{Nd}]','')}};$previous=$row.cells
        if(@($headers|Where-Object{$_ -in @('setname','questionsetname','screeningquestionsetname','jobspecificquestionsetname')}).Count){if($sheet.name -match '(?i)job.?specific' -or $headers -contains 'jobspecificquestionsetname'){[void]$detected.Add('job_specific_sets')}else{[void]$detected.Add('question_sets')}}
        if(@($headers|Where-Object{$_ -in @('applicationfieldname','fieldname')}).Count -and $headers -contains 'fieldtype'){[void]$detected.Add('application_fields')}
        if(@($headers|Where-Object{$_ -in @('communicationtemplatename','templatename')}).Count -and @($headers|Where-Object{$_ -in @('templatetype','communicationtype')}).Count -and $headers -contains 'emailbody'){[void]$detected.Add('communication_templates')}
        if(@($headers|Where-Object{$_ -in @('groupname','accessgroupname')}).Count){[void]$detected.Add('access_groups')}
        if(@($headers|Where-Object{$_ -in @('templatename','offertemplatename')}).Count -and @($headers|Where-Object{$_ -in @('documentpath','filepath')}).Count){[void]$detected.Add('offer_templates')}
        if(@($headers|Where-Object{$_ -in @('questiontype','fieldtype')}).Count -and @($headers|Where-Object{$_ -in @('questionname','questiontitle','screeningquestionname','technicalname')}).Count -and !@($headers|Where-Object{$_ -in @('setname','questionsetname','screeningquestionsetname','jobspecificquestionsetname')}).Count){
            if($sheet.name -match '(?i)job.?specific'){[void]$detected.Add('job_specific_questions')}
            elseif($sheet.name -match '(?i)screening.?question'){[void]$detected.Add('screening_questions')}
            else {[void]$detected.Add('screening_questions');[void]$detected.Add('job_specific_questions')}
        }
    }}
    return ,@($detected)
}
function Read-SRWorkbookInteractive([string]$Path) {
    Add-Type -AssemblyName System.Windows.Forms;Add-Type -AssemblyName System.Drawing
    $f=New-Object Windows.Forms.Form;$f.Text='Reading implementation workbook';$f.Size=New-Object Drawing.Size(620,210);$f.StartPosition='CenterScreen';$f.FormBorderStyle='FixedDialog';$f.MaximizeBox=$false
    $label=New-Object Windows.Forms.Label;$label.SetBounds(20,20,560,60);$label.Text='Opening saved workbook. No Excel or macros will run.';$f.Controls.Add($label)
    $bar=New-Object Windows.Forms.ProgressBar;$bar.SetBounds(20,85,560,22);$bar.Style='Marquee';$f.Controls.Add($bar)
    $cancel=New-Object Windows.Forms.Button;$cancel.Text='Cancel import';$cancel.SetBounds(440,120,140,30);$f.Controls.Add($cancel)
    $state=@{cancelled=$false};$cancel.Add_Click({$state.cancelled=$true;$cancel.Enabled=$false;$label.Text='Cancelling import...'});$f.Add_FormClosing({$state.cancelled=$true})
    $progress={param($stage,$sheet,$row,$done,$total) [Windows.Forms.Application]::DoEvents();if($state.cancelled){throw [OperationCanceledException]::new('Workbook import cancelled. No writes occurred.')};$label.Text=$stage+$(if($sheet){' - '+$sheet}else{''})+$(if($row){' - worksheet row '+$row}else{''});if($total -gt 0){$bar.Style='Continuous';$bar.Maximum=$total;$bar.Value=[Math]::Min($total,$done)};[Windows.Forms.Application]::DoEvents()}
    try{$f.Show();[Windows.Forms.Application]::DoEvents();return Read-SRWorkbook $Path -SkipDocuments -OnProgress $progress}finally{$f.Dispose()}
}
function New-SRRunSettings($Modules,[string]$Mode,[string]$TenantId,[string]$VisibleLabel,[bool]$Confirmed,[bool]$Authorized,[string]$Discovery,[bool]$Hidden,[int]$DiversityPolicy) {
    $allowed=@('departments','fields','values','applications','applicationValues','offers','processes','screening_questions','job_specific_questions','question_sets','job_specific_sets','access_groups','offer_templates','application_fields','communication_templates')
    if(!@($Modules).Count -or @($Modules|Where-Object{$_ -notin $allowed}).Count){throw 'Select at least one recognized configuration module.'}
    if($Discovery -notin @('AUTO','FULL','TARGETED') -or $DiversityPolicy -notin @(0,1,2)){throw 'Invalid discovery or diversity policy.'}
    if($Mode -notin @('Analyze','Create','Update')){throw 'Select Analyze, Create or Update.'}
    $tenant=$TenantId.Trim();$target=$null
    if($tenant){if($tenant -notmatch '^[a-zA-Z0-9_-]{3,100}$'){throw 'Tenant ID must match the visible banner exactly.'}
        $label=$VisibleLabel.Normalize([Text.NormalizationForm]::FormKC).Trim() -replace '\s+',' '
        if($label){if(!$Confirmed -or $label.Length -gt 350 -or !$label.EndsWith('('+$tenant+')',[StringComparison]::Ordinal)){throw 'Confirm the exact full visible tenant banner ending with the supplied ID in parentheses.'};$target=@{kind='VISIBLE_TENANT_ID';label=$label;confirmed=$true}}
    }
    else {$label=$VisibleLabel.Normalize([Text.NormalizationForm]::FormKC).Trim() -replace '\s+',' ';if(!$Confirmed -or $label.Length -gt 180 -or $label -notmatch '(?i)\b(dev|test|demo|sandbox)\b'){throw 'Without a tenant ID, supply the exact unique visible DEV/test/demo/sandbox label and confirm the test environment. A company name alone is insufficient.'};$target=@{kind='VISIBLE_TEST_LABEL';label=$label;testConfirmed=$true}}
    if($Mode -ne 'Analyze' -and !$tenant -and @($Modules|Where-Object{$_ -in @('access_groups','communication_templates')}).Count){throw 'Access Group and Communication Template writes require an exact tenant ID.'}
    if($Mode -ne 'Analyze' -and !$Authorized){throw 'Execution requires explicit authorization for the captured integration in the selected tenant.'}
    $settings=@{interactiveResolution=$true;modules=@($Modules|Select-Object -Unique);mode=$Mode;tenantId=$tenant;internalApproved=$Authorized;discoveryMode=$Discovery;policy=@{includeHiddenRows=$Hidden;diversityBlankNo=($DiversityPolicy -eq 1);diversityColorPolicy=if($DiversityPolicy -eq 2){'BLACK_BLANK_NO'}else{'STRICT'}}}
    if($target){$settings.target=$target};return $settings
}
function Import-SRWebSettings([string]$Path) {
    if((Get-Item -LiteralPath $Path).Length -gt 16384){throw 'Settings file exceeds size limit.'}
    $j=Get-Content -LiteralPath $Path -Raw -Encoding UTF8|ConvertFrom-Json
    if($j.schema -ne 'SR_RUN_SELECTION_V1' -or $j.modules -isnot [Array] -or $j.confirmed -isnot [bool] -or $j.authorized -isnot [bool] -or $j.hidden -isnot [bool] -or ($j.diversityPolicy -isnot [int] -and $j.diversityPolicy -isnot [long])){throw 'Invalid operation selection file.'}
    foreach($k in @('mode','tenantId','visibleLabel','discovery')){if($j.$k -isnot [string]){throw ('Invalid settings field: '+$k)}}
    if(@($j.modules|Where-Object{$_ -isnot [string]}).Count){throw 'Invalid module identifiers.'}
    return New-SRRunSettings $j.modules $j.mode $j.tenantId $j.visibleLabel $j.confirmed $j.authorized $j.discovery $j.hidden $j.diversityPolicy
}
function Show-SRSettings($Book) {
    Add-Type -AssemblyName System.Windows.Forms;Add-Type -AssemblyName System.Drawing
    if($script:SRSelectorPath -and (Test-Path -LiteralPath $script:SRSelectorPath)){
        $choice=[Windows.Forms.MessageBox]::Show('Use the browser operation selector? Yes opens the local webpage. No uses the native Windows form.','Choose configuration operations','YesNoCancel','Question')
        if($choice -eq 'Cancel'){return $null}
        if($choice -eq 'Yes'){
            Start-Process -FilePath $script:SRSelectorPath
            [void][Windows.Forms.MessageBox]::Show('Choose modules, mode and target in the webpage. Download the selection JSON, then select that file. A separate plan approval is still required.','Import operation selection','OK','Information')
            $selection=New-Object Windows.Forms.OpenFileDialog;$selection.Title='Choose downloaded SR selection JSON';$selection.Filter='SR operation selection (*.json)|*.json'
            try{if($selection.ShowDialog() -ne 'OK'){return $null};return Import-SRWebSettings $selection.FileName}finally{$selection.Dispose()}
        }
    }
    $f=New-Object Windows.Forms.Form;$f.Text='SmartRecruiters - Choose what to build';$f.Size=New-Object Drawing.Size(900,760);$f.MinimumSize=New-Object Drawing.Size(900,760);$f.StartPosition='CenterScreen';$f.AutoScaleMode='Dpi'
    $layout=New-Object Windows.Forms.TableLayoutPanel;$layout.Dock='Fill';$layout.Padding=New-Object Windows.Forms.Padding(20);$layout.ColumnCount=2;$layout.RowCount=10
    [void]$layout.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent',55)));[void]$layout.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent',45)))
    foreach($height in @(54,28,160,36,45,55,55,62,95,45)){[void]$layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('Absolute',$height)))};$f.Controls.Add($layout)
    $intro=New-Object Windows.Forms.Label;$intro.Text=([IO.Path]::GetFileName($Book.path))+' - '+$Book.sheets.Count+' worksheets. Select only the configurations you want. Other modules will not be executed.';$intro.Dock='Fill';$layout.Controls.Add($intro,0,0);$layout.SetColumnSpan($intro,2)
    $title=New-Object Windows.Forms.Label;$title.Text='1. What do you want to build?';$title.Dock='Fill';$layout.Controls.Add($title,0,1)
    $modeLabel=New-Object Windows.Forms.Label;$modeLabel.Text='2. Review or execute';$modeLabel.Dock='Fill';$layout.Controls.Add($modeLabel,1,1)
    $detected=Get-SRDetectedModules $Book;$ids=@('screening_questions','job_specific_questions','question_sets','job_specific_sets','access_groups','offer_templates','application_fields','communication_templates');$names=@('Screening Questions','Job-Specific Questions','Screening Question Sets','Job-Specific Sets - review only','Access Groups - create/update and detail verification','Offer Templates - local validation only','Application Fields - review only','Communication Templates - generic email creation')
    $list=New-Object Windows.Forms.CheckedListBox;$list.Dock='Fill';$list.CheckOnClick=$true;$list.IntegralHeight=$false
    for($i=0;$i -lt $ids.Count;$i++){[void]$list.Items.Add($names[$i]+$(if($detected -contains $ids[$i]){' [table detected]'}else{' [no table detected]'}),$false)};$layout.Controls.Add($list,0,2)
    $modePanel=New-Object Windows.Forms.FlowLayoutPanel;$modePanel.Dock='Fill';$modePanel.FlowDirection='TopDown';$modePanel.WrapContents=$false
    $mode=New-Object Windows.Forms.ComboBox;$mode.DropDownStyle='DropDownList';$mode.Width=320;[void]$mode.Items.AddRange(@('Analyze','Create','Update'));$mode.SelectedIndex=0;$modePanel.Controls.Add($mode)
    $modeHelp=New-Object Windows.Forms.Label;$modeHelp.Size=New-Object Drawing.Size(320,90);$modeHelp.Text='Analyze produces a review report. Create and Update request batch approval before any supported write. Unsupported capabilities remain explicit review records.';$modePanel.Controls.Add($modeHelp);$layout.Controls.Add($modePanel,1,2)
    $choose=New-Object Windows.Forms.FlowLayoutPanel;$choose.Dock='Fill';$chooseDetected=New-Object Windows.Forms.Button;$chooseDetected.Text='Select detected';$chooseDetected.Width=150;$choose.Controls.Add($chooseDetected);$clear=New-Object Windows.Forms.Button;$clear.Text='Clear selection';$clear.Width=150;$choose.Controls.Add($clear);$layout.Controls.Add($choose,0,3)
    $chooseDetected.Add_Click({for($i=0;$i -lt $ids.Count;$i++){$list.SetItemChecked($i,($detected -contains $ids[$i]))}});$clear.Add_Click({for($i=0;$i -lt $ids.Count;$i++){$list.SetItemChecked($i,$false)}})
    $targetTitle=New-Object Windows.Forms.Label;$targetTitle.Text='3. Identify the authorized tenant. ID + exact full banner permits non-test targeting.';$targetTitle.Dock='Fill';$layout.Controls.Add($targetTitle,0,4);$layout.SetColumnSpan($targetTitle,2)
    $tenant=New-Object Windows.Forms.TextBox;$tenant.Dock='Top';$tenant.AccessibleName='Tenant ID (required for non-test target)';$tenantLabel=New-Object Windows.Forms.Label;$tenantLabel.Text='Tenant ID shown in banner (if available)';$tenantLabel.Dock='Top';$tenantPanel=New-Object Windows.Forms.Panel;$tenantPanel.Dock='Fill';$tenantPanel.Controls.Add($tenant);$tenant.Top=24;$tenant.Dock='None';$tenant.Width=420;$tenantPanel.Controls.Add($tenantLabel);$layout.Controls.Add($tenantPanel,0,5)
    $visibleLabel=New-Object Windows.Forms.TextBox;$visibleLabel.Width=335;$visibleLabel.Top=24;$visibleLabel.AccessibleName='Exact full visible banner';$labelCaption=New-Object Windows.Forms.Label;$labelCaption.Text='Full visible banner (required for non-test)';$labelCaption.Dock='Top';$labelPanel=New-Object Windows.Forms.Panel;$labelPanel.Dock='Fill';$labelPanel.Controls.Add($visibleLabel);$labelPanel.Controls.Add($labelCaption);$layout.Controls.Add($labelPanel,1,5)
    $confirm=New-Object Windows.Forms.CheckBox;$confirm.Text='I confirm the exact banner identifies the tenant I am authorized to configure';$confirm.Dock='Fill';$layout.Controls.Add($confirm,0,6);$layout.SetColumnSpan($confirm,2)
    $authorize=New-Object Windows.Forms.CheckBox;$authorize.Text='I am authorized to use the captured integration in this tenant. No credentials or cookies are collected.';$authorize.Dock='Fill';$layout.Controls.Add($authorize,0,7);$layout.SetColumnSpan($authorize,2)
    $options=New-Object Windows.Forms.FlowLayoutPanel;$options.Dock='Fill';$options.FlowDirection='TopDown';$options.WrapContents=$false
    $hidden=New-Object Windows.Forms.CheckBox;$hidden.Text='Include hidden / filtered workbook rows';$hidden.Width=400;$options.Controls.Add($hidden)
    $diversity=New-Object Windows.Forms.ComboBox;$diversity.DropDownStyle='DropDownList';$diversity.Width=420;[void]$diversity.Items.AddRange(@('Diversity: require explicit Yes/No','Reviewed policy: blank Diversity means No','Reviewed policy: black-filled blank means No'));$diversity.SelectedIndex=0;$options.Controls.Add($diversity);$layout.Controls.Add($options,0,8)
    $discovery=New-Object Windows.Forms.ComboBox;$discovery.DropDownStyle='DropDownList';$discovery.Width=320;[void]$discovery.Items.AddRange(@('AUTO','FULL','TARGETED'));$discovery.SelectedIndex=0;$layout.Controls.Add($discovery,1,8)
    $buttons=New-Object Windows.Forms.FlowLayoutPanel;$buttons.Dock='Fill';$buttons.FlowDirection='RightToLeft';$cancel=New-Object Windows.Forms.Button;$cancel.Text='Cancel';$cancel.DialogResult='Cancel';$buttons.Controls.Add($cancel);$ok=New-Object Windows.Forms.Button;$ok.Text='Review selected modules';$ok.Width=200;$buttons.Controls.Add($ok);$layout.Controls.Add($buttons,0,9);$layout.SetColumnSpan($buttons,2);$f.CancelButton=$cancel
    $state=@{settings=$null};$ok.Add_Click({try{$modules=@();foreach($i in $list.CheckedIndices){$modules+=$ids[$i]};$state.settings=New-SRRunSettings $modules ([string]$mode.SelectedItem) $tenant.Text $visibleLabel.Text $confirm.Checked $authorize.Checked ([string]$discovery.SelectedItem) $hidden.Checked $diversity.SelectedIndex;$f.DialogResult='OK';$f.Close()}catch{[void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Review selection','OK','Warning')}})
    try{if($f.ShowDialog() -ne 'OK'){return $null};return $state.settings}finally{$f.Dispose()}
}

function Reset-SRResumeTrace($Frame){if($Frame.phase -ne 'EXECUTE'){return};if(@($Frame.trace|Where-Object{$_.request.write}).Count){Set-SRProperty $Frame 'reconcile' $true};Set-SRProperty $Frame 'trace' @()}
function Invoke-SRBootstrap {
    Add-Type -AssemblyName System.Windows.Forms
    $choice=[Windows.Forms.MessageBox]::Show('Resume an existing run? Choose No to select a new implementation workbook.','SmartRecruiters run','YesNoCancel')
    if($choice -eq 'Cancel'){return @{status='CANCELLED'}}
    if($choice -eq 'Yes'){
        $picker=New-Object Windows.Forms.OpenFileDialog;$picker.Title='Select checkpoint.json from the existing run';$picker.Filter='Run checkpoint|checkpoint.json'
        if($picker.ShowDialog() -ne 'OK'){return @{status='CANCELLED'}}
        $frame=Read-SRHead $picker.FileName
        if(@($frame.settings.modules|Where-Object{$_ -notin @('screening_questions','job_specific_questions','question_sets','job_specific_sets','access_groups','offer_templates','application_fields','communication_templates')}).Count){throw 'This checkpoint contains a module outside the current product scope. Use the preserved historical runtime.'}
        if($frame.version -ne '1.5.1-dev8.2'){throw 'Checkpoint runtime version differs.'}
        if($frame.phase -eq 'COMPLETE'){throw 'This run is already complete. Its reports remain available.'}
        $frame.runDir=[IO.Path]::GetDirectoryName($picker.FileName)
        Set-SRProperty $frame 'workerId' ([Guid]::NewGuid().ToString('N'))
        if($frame.phase -eq 'EXECUTE'){if([Windows.Forms.MessageBox]::Show('Confirm the previous PAD execution has stopped. Active worker leases cannot be taken over; wait 120 seconds after prior activity.','Resume ownership','YesNo') -ne 'Yes'){return @{status='CANCELLED'}};Set-SRProperty $frame 'resumeConfirmedStop' $true;Enter-SRTenantLock $frame}
        Reset-SRResumeTrace $frame
        Add-SRJournal $frame.runDir @{at=[DateTime]::UtcNow.ToString('o');event='RESUME';cursor=$frame.cursor;reconcile=$frame.reconcile}
        return @{status='READY';runDir=$frame.runDir;targetUrl=if(@($frame.settings.modules|Where-Object{$_ -in @('screening_questions','job_specific_questions','question_sets')}).Count){'https://www.smartrecruiters.com/settings/screening-questions/library'}elseif($frame.settings.modules -contains 'access_groups'){'https://www.smartrecruiters.com/settings/permissions/access-groups'}elseif($frame.settings.modules -contains 'application_fields'){'https://www.smartrecruiters.com/settings/configuration/application-fields'}elseif($frame.settings.modules -contains 'communication_templates'){'https://www.smartrecruiters.com/settings/templates/communication-templates'}else{'https://www.smartrecruiters.com/settings/'};frameB64=(ConvertTo-SRB64 (Get-SRCompact $frame))}
    }
    $picker=New-Object Windows.Forms.OpenFileDialog;$picker.Title='Select implementation workbook';$picker.Filter='Excel workbooks|*.xlsx;*.xlsm'
    if($picker.ShowDialog() -ne 'OK'){return @{status='CANCELLED'}}
    $book=Read-SRWorkbookInteractive $picker.FileName
    $settings=Show-SRSettings $book;if(!$settings){return @{status='CANCELLED'}};if($settings.modules -contains 'offer_templates'){$book.documents=Get-SRWorkbookDocuments $book}
    $runId=[DateTime]::Now.ToString('yyyyMMdd_HHmmss')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $runDir=Join-Path $env:LOCALAPPDATA ('SR_Universal\Runs\'+$runId);[void][IO.Directory]::CreateDirectory($runDir)
    $frame=@{version='1.5.1-dev8.2';runId=$runId;runDir=$runDir;phase='DISCOVER';settings=$settings;workbook=$book;trace=@();cursor=0;reconcile=$false;approvedFingerprint='';startedAt=[DateTime]::UtcNow.ToString('o')}
    Save-SRCheckpoint $frame
    Add-SRJournal $runDir @{at=[DateTime]::UtcNow.ToString('o');event='RUN_STARTED';workbookMs=$book.parseMilliseconds;worksheetCount=@($book.sheets).Count;workbookHash=$book.fingerprint;settings=$settings}
    return @{status='READY';runDir=$frame.runDir;targetUrl=if(@($frame.settings.modules|Where-Object{$_ -in @('screening_questions','job_specific_questions','question_sets')}).Count){'https://www.smartrecruiters.com/settings/screening-questions/library'}elseif($frame.settings.modules -contains 'access_groups'){'https://www.smartrecruiters.com/settings/permissions/access-groups'}elseif($frame.settings.modules -contains 'application_fields'){'https://www.smartrecruiters.com/settings/configuration/application-fields'}elseif($frame.settings.modules -contains 'communication_templates'){'https://www.smartrecruiters.com/settings/templates/communication-templates'}else{'https://www.smartrecruiters.com/settings/'};frameB64=(ConvertTo-SRB64 (Get-SRCompact $frame))}
}
function Merge-SROutcome($Record,$Outcome){foreach($name in @('status','code','message','recordId','elapsedMs','details','creationStatus','verificationStatus','activationStatus','action')){if($null -ne $Outcome.$name){Set-SRProperty $Record $name $Outcome.$name}}}
function Get-SRSummary($Records){
    $s=[ordered]@{total=@($Records).Count;eligible=0;failed=0;unconfirmed=0;created=0;updated=0;alreadyExisting=0;duplicatesSkipped=0;conflicts=0;validationFailures=0;activationFailures=0;unresolved=0;fullyVerified=0;receiptVerified=0;questionsOmitted=0;redundantAssignmentsDeduplicated=0}
    foreach($r in $Records){if($r.status -notin @('DUPLICATE_SKIPPED','CONFLICT','REVIEW_REQUIRED','VALIDATION_FAILED','STANDARD_NOT_CREATED')){$s.eligible++};if($r.status -in @('VALIDATION_FAILED','FAILED_PRE_SAVE','ACTIVATION_FAILED')){$s.failed++};if($r.status -eq 'WRITE_UNCONFIRMED'){$s.unconfirmed++};if($r.details.creationStatus -eq 'CREATED' -or $r.status -eq 'CREATED_VERIFIED'){$s.created++};if($r.status -eq 'CREATED_RECEIPT_VERIFIED'){$s.receiptVerified++};if($r.status -eq 'UPDATED_VERIFIED'){$s.updated++};if($r.status -eq 'EXISTING_VERIFIED'){$s.alreadyExisting++};if($r.status -eq 'DUPLICATE_SKIPPED'){$s.duplicatesSkipped++};if($r.status -eq 'CONFLICT' -or ($r.status -eq 'DUPLICATE_SKIPPED' -and $r.code -eq 'DUPLICATE_ASSIGNMENT_CONFLICT')){$s.conflicts++};if($r.status -in @('REVIEW_REQUIRED','VALIDATION_FAILED','FAILED_PRE_SAVE')){$s.validationFailures++};if($r.status -eq 'ACTIVATION_FAILED'){$s.activationFailures++};if($r.status -eq 'WRITE_UNCONFIRMED'){$s.unresolved++};if($r.status -in @('CREATED_VERIFIED','UPDATED_VERIFIED','EXISTING_VERIFIED','RECONCILED_VERIFIED')){$s.fullyVerified++};$s.questionsOmitted+=@($r.details.notices|Where-Object{$_.category -eq 'QUESTION_SKIPPED'}).Count;$s.redundantAssignmentsDeduplicated+=@($r.details.notices|Where-Object{$_.category -eq 'REDUNDANT_ASSIGNMENT'}).Count}
    return $s
}
function Get-SRErrorRows($Records){
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($r in $Records){$d=$r.details;if($r.status -in @('DUPLICATE_SKIPPED','CONFLICT','REVIEW_REQUIRED','VALIDATION_FAILED','FAILED_PRE_SAVE','CREATED_INACTIVE','ACTIVATION_FAILED','WRITE_UNCONFIRMED','TEXT_VERIFIED','CREATED_RECEIPT_VERIFIED')){$rows.Add([pscustomobject]@{severity=if($r.status -eq 'CREATED_RECEIPT_VERIFIED'){'WARNING'}else{'ERROR'};workbook=$d.workbook;worksheet=if($d.worksheet){$d.worksheet}else{$r.source.sheet};sourceRow=if($d.sourceRow){$d.sourceRow}else{$r.source.row};questionSetName=$d.questionSetName;name=$r.name;systemId=if($r.recordId){$r.recordId}else{$d.existingSystemId};jobAdType=$d.jobAdType;organization=$d.organization;criteriaResolution=$d.criteriaResolution;questionTitle=$d.questionTitle;questionId=$d.questionId;questions=$d.questions;errorCategory=$r.code;reason=$r.message;conflictingConfiguration=$d.conflictingConfiguration;conflictingAssignment=$d.conflictingAssignment;proposedAttributes=$d.proposedAttributes;action=$d.action;suggestedCorrection=$d.suggestedCorrection;creationStatus=$d.creationStatus;verificationStatus=$d.verificationStatus;activationStatus=$d.activationStatus})};foreach($n in @($d.notices|Where-Object{$_})){$rows.Add([pscustomobject]@{severity='INFO';workbook=$d.workbook;worksheet=$n.source.sheet;sourceRow=$n.source.row;questionSetName=$d.questionSetName;name=$r.name;systemId=$r.recordId;jobAdType=$d.jobAdType;organization=$d.organization;criteriaResolution=$d.criteriaResolution;questionTitle=$n.questionTitle;questionId=$n.questionId;errorCategory=$n.category;reason=$n.message;action=$n.action;retainedSource=$n.retainedSource;suggestedCorrection=$(if($n.category -eq 'INACTIVE_ORG_OVERLAP'){'Keep inactive until assignment overlap is resolved.'}elseif($n.category -eq 'QUESTION_SKIPPED'){'Select a question to include this row on a future run.'}else{'Keep one exact assignment row when reprocessing.'});creationStatus=$d.creationStatus;verificationStatus=$d.verificationStatus;activationStatus=$d.activationStatus})}}
    return $rows.ToArray()
}
function Export-SRSafeCsv($Rows){
    $safeRows=@($Rows|ForEach-Object{$entry=[ordered]@{};foreach($p in $_.PSObject.Properties){$v=$p.Value;if($null -eq $v){$v=''}elseif($v -isnot [string] -and $v -isnot [ValueType]){$v=ConvertTo-Json -InputObject $v -Depth 50 -Compress};$v=[string]$v;if($v -match '^\s*[=+@-]'){$v="'"+$v};$entry[$p.Name]=$v};[pscustomobject]$entry})
    if(!$safeRows.Count){return '"status"'+[Environment]::NewLine+'"NO_ERRORS"'}
    return (@($safeRows|ConvertTo-Csv -NoTypeInformation) -join [Environment]::NewLine)
}

function Get-SRReport([string]$Directory,$Frame) {
    $file=Join-Path $Directory 'report.json'
    if(Test-Path -LiteralPath $file){$report=Get-Content -LiteralPath $file -Raw -Encoding UTF8|ConvertFrom-Json;$journal=Join-Path $Directory 'journal.jsonl';if(Test-Path -LiteralPath $journal){$byKey=@{};foreach($record in $report.records){$byKey[$record.key]=$record};$stream=[IO.File]::Open($journal,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite);try{$offset=if($report.journalBytes){[long]$report.journalBytes}else{0};[void]$stream.Seek($offset,[IO.SeekOrigin]::Begin);$reader=New-Object IO.StreamReader($stream,[Text.Encoding]::UTF8);while(!$reader.EndOfStream){$line=$reader.ReadLine();if(!$line.Trim()){continue};$event=$line|ConvertFrom-Json;if($event.event -eq 'OUTCOME' -and $byKey.ContainsKey($event.outcome.key)){Merge-SROutcome $byKey[$event.outcome.key] $event.outcome}};Set-SRProperty $report 'journalBytes' $stream.Length}finally{$stream.Dispose()}};return $report}
    if(!$Frame.plan){$Frame=Expand-SRContext $Frame}
    $records=@();foreach($op in $Frame.plan.ops){$records+= [pscustomobject]@{key=$op.key;module=$op.module;name=$op.name;operation=$op.operation;source=$op.object.source;status=if($op.status -eq 'READY' -and $Frame.settings.mode -eq 'Analyze'){'PLANNED'}elseif($op.status -eq 'READY'){'PENDING'}else{$op.status};code=$op.code;message=$op.message;recordId='';elapsedMs=0;details=$op.report;original=if($op.object.originalQuestion){$op.object.originalQuestion}else{$op.object.data};normalized=@{mappingDecisions=$op.object.decisions;questionCategory=$op.object.data.category;type=$op.object.type;inputSize=$op.object.inputSize;selection=$op.object.selection;currency=$op.object.currency;answers=$op.object.answers;diversity=$op.object.diversity;expected=$op.expected}}}
    return [pscustomobject]@{workbook=$Frame.plan.workbookName;moduleChecks=@($Frame.plan.moduleChecks);runId=$Frame.runId;mode=$Frame.settings.mode;startedAt=$Frame.startedAt;updatedAt=[DateTime]::UtcNow.ToString('o');finishedAt=$null;total=$records.Count;records=$records;issues=$Frame.plan.issues;journalBytes=0}
}
function Write-SRReport($Frame,$Outcome,[string]$DashboardTemplate,[switch]$Final) {
    $reportClock=[Diagnostics.Stopwatch]::StartNew()
    $file=Join-Path $Frame.runDir 'dashboard.html'
    if(!$Final -and $Frame.cursor % 20 -ne 0 -and !$Outcome.halt -and !$Outcome.code -and [IO.File]::Exists($file) -and ([DateTime]::UtcNow-[IO.File]::GetLastWriteTimeUtc($file)).TotalSeconds -lt 3){return}
    $report=Get-SRReport $Frame.runDir $Frame
    if($Outcome){$record=@($report.records|Where-Object{$_.key -eq $Outcome.key});if($record.Count -ne 1){throw 'Outcome identity does not match exactly one report record.'};Merge-SROutcome $record[0] $Outcome}
    Set-SRProperty $report 'summary' (Get-SRSummary $report.records)
    $errorRows=@(Get-SRErrorRows $report.records)
    foreach($issue in @($report.issues|Where-Object{$_.code -in @('DUPLICATE_HEADER','UNRECOGNIZED_WORKSHEET','SET_GROUP_REVIEW','ORPHAN_ANSWERS')})){$errorRows+= [pscustomobject]@{severity='ERROR';workbook=$report.workbook;worksheet=$issue.source.sheet;sourceRow=$issue.source.row;questionSetName='';systemId='';errorCategory=$issue.code;reason=$issue.message;action='SKIP_UNRESOLVED_TABLE_OR_ROW';suggestedCorrection='Correct the indicated table heading/grouping and run Analyze again.'}}
    $report.summary.validationFailures+=@($report.issues|Where-Object{$_.code -in @('DUPLICATE_HEADER','UNRECOGNIZED_WORKSHEET','SET_GROUP_REVIEW','ORPHAN_ANSWERS')}).Count
    Set-SRProperty $report 'errors' $errorRows
    $report.updatedAt=[DateTime]::UtcNow.ToString('o');if($Final){$report.finishedAt=$report.updatedAt}
    Write-SRAtomic (Join-Path $Frame.runDir 'report.json') (ConvertTo-Json -InputObject $report -Depth 100 -Compress)
    if($Final -or ($Frame.cursor % 20 -eq 0) -or $Outcome.halt -or $Outcome.code){
        $rows=@($report.records|ForEach-Object{[pscustomobject]@{module=$_.module;name=$_.name;operation=$_.operation;status=$_.status;code=$_.code;message=$_.message;recordId=$_.recordId;workbook=$_.details.workbook;worksheet=$_.source.sheet;sourceRow=$_.source.row;details=$_.details}})
        Write-SRAtomic (Join-Path $Frame.runDir 'report.csv') (Export-SRSafeCsv $rows)
        Write-SRAtomic (Join-Path $Frame.runDir 'execution.json') (ConvertTo-Json -InputObject $report -Depth 100 -Compress)
        Write-SRAtomic (Join-Path $Frame.runDir 'execution.csv') (Export-SRSafeCsv $rows)
        Write-SRAtomic (Join-Path $Frame.runDir 'errors.json') (ConvertTo-Json -InputObject @($report.errors) -Depth 100 -Compress)
        Write-SRAtomic (Join-Path $Frame.runDir 'errors.csv') (Export-SRSafeCsv @($report.errors))
    }
    $html=$DashboardTemplate.Replace('__SR_DATA_B64__',(ConvertTo-SRB64 $report))
    Write-SRAtomic $file $html
    try{Add-SRJournal $Frame.runDir @{at=[DateTime]::UtcNow.ToString('o');event='REPORT_TIMING';elapsedMs=$reportClock.ElapsedMilliseconds;cursor=$Frame.cursor}}catch{}
}
# Called only under admission.guard. A timeout alone cannot settle a write.
function Retire-SRIdleOwner($Owner,[string]$Path) {
    $id=[string]$Owner.runId
    if($id -cnotmatch '^\d{8}_\d{6}_[a-fA-F0-9]{8}$' -or !$Owner.heartbeatUtc){throw "Cannot verify tenant lock owner '$id'. No write dispatched."}
    $run=Join-Path (Join-Path $env:LOCALAPPDATA 'SR_Universal\Runs') $id
    $cp=Join-Path $run 'checkpoint.json'
    $log=Join-Path $run 'journal.jsonl'
    $now=[DateTime]::UtcNow
    if(($now-(ConvertTo-SRUtc $Owner.heartbeatUtc)).TotalSeconds -le 120){throw "Run $id was active in the last 120 seconds. Wait for it to finish. No new write dispatched."}
    try {
        if($Owner.runDir -ine $run -or !(Test-Path -LiteralPath $cp -PathType Leaf) -or !(Test-Path -LiteralPath $log -PathType Leaf)){throw 'Missing or inconsistent run files.'}
        foreach($file in @($cp,$log)){
            if(($now-(Get-Item -LiteralPath $file).LastWriteTimeUtc).TotalSeconds -le 120){throw 'Recent run activity. Wait 120 seconds after the last activity.'}
        }
        $state=Read-SRHead $cp
        if($state.runId -cne $id -or $state.runDir -ine $run -or $state.phase -notin @('APPROVAL','EXECUTE','COMPLETE') -or ($state.workerId -and $state.workerId -cne $Owner.workerId)){throw 'Inconsistent checkpoint identity or phase.'}
        if($state.reconcile -or @($state.trace|Where-Object{$_.request.write}).Count){throw 'Checkpoint contains a pending write or reconciliation.'}
        $started=$false;$pending=$false;$cursor=-1
        foreach($line in [IO.File]::ReadLines($log)){
            if([string]::IsNullOrWhiteSpace($line)){continue}
            $entry=ConvertFrom-Json -InputObject $line -ErrorAction Stop
            if(!$started){
                if($entry.event -cne 'RUN_STARTED' -or !$entry.settings -or $entry.settings.tenantId -cne $state.settings.tenantId){throw 'Run header mismatch.'}
                $started=$true
                continue
            }
            switch($entry.event){
                'WRITE_INTENT' {
                    if($null -eq $entry.cursor -or ($pending -and $cursor -ne $entry.cursor)){throw 'Unsettled write cursor.'}
                    $pending=$true;$cursor=$entry.cursor
                }
                'REQUEST_RECEIPT' {if($entry.write -and !$pending){throw 'Missing write intent.'}}
                'OUTCOME' {
                    $result=$entry.outcome
                    if(!$result.status -or ($result.halt -and ($pending -or $result.status -ne "VALIDATION_FAILED")) -or $result.status -eq 'WRITE_UNCONFIRMED'){throw "Unresolved outcome $($result.status)."}
                    if($pending){
                        if($result.status -notin @('CREATED_VERIFIED','UPDATED_VERIFIED','RECONCILED_VERIFIED','CREATED_INACTIVE') -or !$result.recordId -or $null -eq $state.cursor -or $state.cursor -le $cursor){throw 'A save lacks verified completion.'}
                        $pending=$false
                    }
                }
                'RESUME' {if($entry.reconcile){$pending=$true}}
                'ERROR' {}
                'BATCH_APPROVED' {}
                'WORKBOOK_READ' {}
                'FRAME_TIMING' {}
                'REPORT_TIMING' {}
                'TICK_TIMING' {}
                'TRANSFER_STATS' {}
                'WORKER_TIMING' {}
                'API_TIMING' {}
                'RESOLUTION_WAIT' {}
                default {throw 'Unknown journal entry.'}
            }
        }
        if(!$started -or $pending){throw 'Incomplete journal or unresolved write.'}
        # Fence a paused worker even after the replacement run finishes.
        Write-SRAtomic (Join-Path $run 'retired.flag') $now.ToString('o')
        [IO.File]::Move($Path,($Path+'.'+$id+'.retired'))
    }catch{throw "Run $id still blocks execution. $($_.Exception.Message) Check the prior run before resuming $cp"}
}
function Enter-SRTenantLock($Frame) {
    if(!$Frame.workerId){Set-SRProperty $Frame 'workerId' ([Guid]::NewGuid().ToString('N'))}
    $dir=Join-Path $env:LOCALAPPDATA 'SR_Universal\Locks';[void][IO.Directory]::CreateDirectory($dir)
    $name=([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($(if($Frame.settings.tenantId){$Frame.settings.tenantId}elseif($Frame.settings.target.kind -eq 'VISIBLE_TEST_LABEL'){'NO_ID_TEST_ENVIRONMENT'}else{throw 'Target identity is missing; no execution lock can be acquired.'}))))).Replace('-','')+'.json';$path=Join-Path $dir $name
    $guard=[IO.File]::Open((Join-Path $dir 'admission.guard'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try {
        if(Test-Path -LiteralPath (Join-Path $Frame.runDir 'retired.flag')){throw 'This idle run was retired. Start fresh with the workbook.'}
        # A bulk run reserves the tenant while pending, stopped or uncertain.
        $bulkRoot=Join-Path $env:LOCALAPPDATA 'SR_Universal/ConfigReviews'
        if(Test-Path -LiteralPath $bulkRoot){
            foreach($file in Get-ChildItem -LiteralPath $bulkRoot -Filter '*.bulk.json'){
                $tenantName=$file.Name.Substring(0,$file.Name.Length-10)
                if($Frame.settings.tenantId -and $tenantName -ine $Frame.settings.tenantId){continue}
                $batch=Read-BulkHead $file.FullName
                if($tenantName -cne $batch.company){throw 'CHECKPOINT_DRIFT'}
                if($batch.status -notin @('COMPLETE','CANCELLED')){throw 'A bulk checkpoint reserves this tenant. Finish or safely cancel the batch first.'}
            }
        }

        $noId=!$Frame.settings.tenantId
        foreach($other in Get-ChildItem -LiteralPath $dir -Filter '*.json'){
            $entry=Get-Content -LiteralPath $other.FullName -Raw -Encoding UTF8|ConvertFrom-Json
            if($entry.runId -ne $Frame.runId -and ($other.FullName -ieq $path -or $noId -or $entry.identityMode -eq 'VISIBLE_TEST_LABEL')){
                Retire-SRIdleOwner $entry $other.FullName
            }
        }
        if(Test-Path -LiteralPath $path){$owner=Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json
            if($owner.runId -ne $Frame.runId){throw 'Tenant owner changed during recovery. No write dispatched.'}
            if($owner.workerId -ne $Frame.workerId){$stale=$owner.heartbeatUtc -and ([DateTime]::UtcNow-(ConvertTo-SRUtc $owner.heartbeatUtc)).TotalSeconds -gt 120
                if(!$stale -or !$Frame.resumeConfirmedStop){throw 'Another worker owns this run. Stop the prior PAD execution, wait 120 seconds after its last activity, and explicitly resume; no write was dispatched.'}
            }
        }
        Write-SRAtomic $path (ConvertTo-Json -InputObject @{runId=$Frame.runId;runDir=$Frame.runDir;workerId=$Frame.workerId;identityMode=if($Frame.settings.tenantId){'TENANT_ID'}else{'VISIBLE_TEST_LABEL'};heartbeatUtc=[DateTime]::UtcNow.ToString('o')} -Compress)
    }finally{$guard.Dispose()}
}
function Exit-SRTenantLock($Frame) {
    $dir=Join-Path $env:LOCALAPPDATA 'SR_Universal\Locks';if(!(Test-Path -LiteralPath $dir)){return}
    $guard=[IO.File]::Open((Join-Path $dir 'admission.guard'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try {
        foreach($file in Get-ChildItem -LiteralPath $dir -Filter '*.json'){$owner=Get-Content -LiteralPath $file.FullName -Raw|ConvertFrom-Json;if($owner.runId -eq $Frame.runId -and $owner.workerId -eq $Frame.workerId){Remove-Item -LiteralPath $file.FullName}}
    }finally{$guard.Dispose()}
}
function Read-SRDirectRequest($Stream,[string]$Authority,[string]$Route,[int]$MaxBytes=1048576) {
    # Bounded HTTP/1.x parser; never follows arbitrary paths or accepts other origins.
    $watch=[Diagnostics.Stopwatch]::StartNew()
    $head=New-Object 'Collections.Generic.List[byte]'
    while($head.Count -lt 12288){
        if($watch.Elapsed.TotalSeconds -gt 5){throw 'Request deadline exceeded.'}
        $n=$Stream.ReadByte();if($n -lt 0){throw 'Incomplete request.'};$head.Add([byte]$n)
        $i=$head.Count
        if($i -ge 4 -and $head[$i-4] -eq 13 -and $head[$i-3] -eq 10 -and $head[$i-2] -eq 13 -and $head[$i-1] -eq 10){break}
    }
    if($head.Count -ge 12288){throw 'Request headers too large.'}
    $lines=[Text.Encoding]::ASCII.GetString($head.ToArray()) -split "\r\n"
    if($lines[0] -cnotmatch '^(GET|POST) ([^ ]+) HTTP/1\.[01]$'){throw 'Invalid request line.'}
    $method=$Matches[1];$path=$Matches[2];$headers=@{}
    foreach($line in $lines|Select-Object -Skip 1){
        if(!$line){continue};$at=$line.IndexOf(':');if($at -lt 1){throw 'Invalid request header.'}
        $key=$line.Substring(0,$at).Trim().ToLowerInvariant();if($headers.ContainsKey($key)){throw 'Duplicate request header.'};$headers[$key]=$line.Substring($at+1).Trim()
    }
    if($headers['host'] -cne $Authority -or $path -cne $Route){return @{status=404}}
    if($method -eq 'GET'){return @{status=200;method='GET'}}
    if($headers['origin'] -cne ('http://'+$Authority) -or $headers.ContainsKey('transfer-encoding') -or $headers['content-type'] -cne 'application/json'){return @{status=403}}
    $length=0
    if(![int]::TryParse([string]$headers['content-length'],[ref]$length) -or $length -lt 1 -or $length -gt $MaxBytes){return @{status=400}}
    $body=New-Object byte[] $length;$offset=0
    while($offset -lt $length){if($watch.Elapsed.TotalSeconds -gt 45){throw 'Request deadline exceeded.'};$n=$Stream.Read($body,$offset,$length-$offset);if($n -le 0){throw 'Incomplete request body.'};$offset+=$n}
    return @{status=200;method='POST';body=([Text.UTF8Encoding]::new($false,$true).GetString($body))}
}
function Send-SRDirectResponse($Stream,[int]$Status,[string]$Type,[string]$Body) {
    $bytes=[Text.Encoding]::UTF8.GetBytes($Body)
    $reason=switch($Status){200{'OK'} 400{'Bad Request'} 403{'Forbidden'} 404{'Not Found'} default{'Error'}}
    $headers="HTTP/1.1 $Status $reason`r`nContent-Type: $Type; charset=utf-8`r`nContent-Length: $($bytes.Length)`r`nConnection: close`r`nCache-Control: no-store`r`nReferrer-Policy: no-referrer`r`nX-Content-Type-Options: nosniff`r`nContent-Security-Policy: default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'`r`n`r`n"
    $h=[Text.Encoding]::ASCII.GetBytes($headers);$Stream.Write($h,0,$h.Length);$Stream.Write($bytes,0,$bytes.Length);$Stream.Flush()
}

# This page is a local, read-only view. All decisions still go through the one-time
# loopback listener with the exact origin, route, expiry and explicit user input.
function Initialize-SRMonitor($Frame){
 $dir=$Frame.runDir
 $html=@'
<!doctype html>
<html lang="en"><head><meta charset="UTF-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="no-referrer"><title>Running · Config Studio</title>
<link rel="icon" id="icon" href="data:,">
<style>
*{box-sizing:border-box}body{margin:0;background:#131416;color:#f5f6f8;font:16px/1.55 system-ui}main{max-width:1050px;margin:6vh auto;padding:0 26px}header,.split,nav{display:flex;gap:18px;flex-wrap:wrap;justify-content:space-between;align-items:center}header{border-bottom:1px solid #414348;padding-bottom:18px}small,header span,#meta,time,footer{color:#b5b8c1}strong{color:#ffcf22;font-weight:650}h1{font-size:clamp(25px,4vw,40px);line-height:1.2;margin:16px 0 8px}section{margin:30px 0;padding:26px;background:#202125;border:1px solid #373940;border-radius:14px;border-top:4px solid #e6b638}section[data-kind=wait]{border-top-color:#ffa564}section[data-kind=done]{border-top-color:#65d7ae}section[data-kind=error]{border-top-color:#f38989}p{overflow-wrap:anywhere}time{font-variant-numeric:tabular-nums}a{color:#ffda63;font-weight:600}#act{background:#ffd331;color:#181819;text-decoration:none;border-radius:7px;padding:12px 18px}nav{justify-content:flex-start;margin-top:24px}#stale{color:#ffcd9b}li{padding:8px 0;display:flex;gap:20px;border-bottom:1px solid #333}li time{min-width:90px}ul{padding:0}h2{font-size:19px}footer{font-size:14px}[hidden]{display:none!important}
</style></head>
<body><main><header><strong>Config Automation Studio</strong><span id="run"></span><time id="elapsed"></time></header>
<p id="meta"></p>
<section id="panel"><div class="split"><strong id="badge">CONNECTING</strong><time id="age"></time></div>
<h1 id="stage" role="status">Reading run status…</h1><p id="detail"></p>
<p id="stale"></p><nav><a id="act" hidden>Review</a><a id="report" target="details" href="dashboard.html" hidden>View report</a><a id="timing" target="details" href="timing.html" hidden>View timings</a></nav>
</section>
<iframe title="Run details" name="details" id="details" hidden style="width:100%;height:65vh;border:0"></iframe><h2>Recent activity</h2><ul id="events"></ul>
<footer>Live updates come from this run folder. Return here after reviewing a decision. Closing this tab does not stop PAD. Reopen run.html to continue checking progress.</footer>
</main><script>
const $=id=>document.getElementById(id),duration=n=>{const s=Math.max(0,Math.floor(n/1000));return Math.floor(s/60)+'m '+String(s%60).padStart(2,'0')+'s'};
let last='',state=null,timer;
for(const k of ['timing','report'])$(k).onclick=()=>{$('details').hidden=false};
function tick(){
 if(!state)return;
 const age=Date.now()-Date.parse(state.at);
 $('age').textContent=state.end?'Last update '+new Date(state.at).toLocaleTimeString():'Last update '+duration(age)+' ago';
 $('elapsed').textContent=duration((state.end?Date.parse(state.at):Date.now())-Date.parse(state.start))+' elapsed';
 const expired=state.until&&Date.now()>=Date.parse(state.until);
 $('stale').textContent=expired?'Review window elapsed. Check PAD before restarting.':state.until?'Review closes in '+duration(Date.parse(state.until)-Date.now()):age>90000&&!state.end?'No recent update. Check the current PAD action before restarting.':'';
 if(expired)$('act').hidden=true;
}
window.srStatus=b64=>{
 const s=JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(b64),c=>c.charCodeAt(0))));
 if(last===s.at)return;
 state=s;last=s.at;
 $('run').textContent=s.run;$('meta').textContent=s.meta;
 $('panel').dataset.kind=s.kind;
 const label={wait:'Action needed',done:'Finished',error:'Check run',active:'Running'}[s.kind];
 document.title=(s.kind==='wait'?'● ':'')+label+' · '+s.stage;
 $('icon').href='data:image/svg+xml,'+encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 20"><circle cx="10" cy="10" r="9" fill="'+({wait:'#ff752f',active:'#ffcf22',done:'#65d7ae',error:'#ff5555'}[s.kind])+'"/></svg>');
 $('badge').textContent=label.toUpperCase();$('stage').textContent=s.stage;$('detail').textContent=s.detail;
 $('report').hidden=!s.report;$('timing').hidden=!s.timing;
 $('act').hidden=true;$('act').removeAttribute('href');
 if(s.kind==='wait'&&/^http:\/\/127\.0\.0\.1:\d+\/run\/[a-f0-9]{32}$/.test(s.link)){$('act').href=s.link;$('act').textContent=s.action;$('act').hidden=false}
 $('events').replaceChildren();
 for(const e of s.events){const li=document.createElement('li'),t=document.createElement('time');t.textContent=new Date(e.at).toLocaleTimeString();li.append(t,document.createTextNode(e.stage));$('events').append(li)}
 tick();
};
function poll(){
 clearTimeout(timer);
 const script=document.createElement('script');script.src='run-state.js?v='+Date.now();
 script.onload=script.onerror=()=>{script.remove();tick();timer=setTimeout(poll,2000)};document.head.append(script);
}
window.addEventListener('pageshow',()=>{last='';$('act').hidden=true;poll()});
</script></body></html>

'@
 $api=if($Frame.settings.publicApi){'API '+(Get-SRApiIdentifier $Frame.settings)}else{''}
 $browser=if($Frame.settings.internalApproved){'Browser '+$(if($Frame.settings.tenantId){$Frame.settings.tenantId}else{$Frame.settings.target.label})}else{''}
 $meta=(@($Frame.settings.mode,$api,$browser,($Frame.settings.modules -join ', '),($Frame.settings.policy.studio -join ', '))|Where-Object{$_}) -join '  /  '
 $info=@{run=$Frame.runId;start=[datetime]::UtcNow.ToString('o');meta=$meta}
 Write-SRAtomic (Join-Path $dir 'run-info.json') (ConvertTo-Json -InputObject $info -Compress)
 Write-SRAtomic (Join-Path $dir 'run.html') $html
 Set-SRRunStatus $dir 'ATTACH_CHROME' 'Connecting to the selected Chrome tab. No workbook rows have been read yet.'
}
function Set-SRRunStatus($Directory,[string]$Stage,[string]$Detail='',[string]$Link='',[string]$Until=''){
 $infoPath=Join-Path $Directory 'run-info.json'
 if(![IO.File]::Exists($infoPath)){return}
 try{
  $info=[IO.File]::ReadAllText($infoPath)|ConvertFrom-Json
  $labels=@{ATTACH_CHROME='Connecting to Chrome';READ_WORKBOOK='Reading workbook';PREPARE_FRAME='Preparing workbook data';FRAME_READY='Sending data to the browser';UPLOAD='Transferring workbook data';RECEIVE='Receiving browser results';PROCESS_TICK='Validating results';REQUEST='Preparing next request';CONTINUE='Continuing the plan';REQUEST_RECEIPT='Checking response';DISPATCH_REQUEST='Running browser request';PUBLIC_READ='Reading public API';PUBLIC_WRITE='Sending approved API change';RESOLVE='Workbook choices needed';APPROVAL='Review changes before saving';RESUMING='Processing your decision';ERROR='Processing stopped';CANCELLED='Cancelled'}
  $title=if($labels[$Stage]){$labels[$Stage]}else{$Stage}
  $kind=if($Link){'wait'}elseif($Stage -match '^(ERROR|HALTED|CANCELLED|CHECK WORKBOOK)'){'error'}elseif($Stage -match '^(COMPLETE|ANALYSIS ONLY|NO WRITES|FINISHED /)'){'done'}else{'active'}
  $now=[datetime]::UtcNow.ToString('o')
  $dest=Join-Path $Directory 'run-state.js'
  $history=@()
  if($Stage -ne 'ATTACH_CHROME' -and [IO.File]::Exists($dest)){
   try{
    $line=[IO.File]::ReadAllText($dest)
    if($line -cmatch "^window.srStatus\('([A-Za-z0-9+/=]+)'\);$"){$history=@((ConvertFrom-SRB64 $Matches[1]).events|Select-Object -First 6)}
   }catch{}
  }
  if($history.Count -and $history[0].stage -eq $title){$history=@($history|Select-Object -Skip 1)}
  $info|Add-Member -NotePropertyMembers @{stage=$title;at=$now;detail=$Detail;kind=$kind;end=($kind -in @('done','error'));link=$Link;until=$Until;action=$(if($Stage -eq 'APPROVAL'){'Review plan'}else{'Resolve choices'});events=(@(@{stage=$title;at=$now})+$history);report=[IO.File]::Exists((Join-Path $Directory 'dashboard.html'));timing=[IO.File]::Exists((Join-Path $Directory 'timing.html'))}
  $js="window.srStatus('"+(ConvertTo-SRB64 $info)+"');"
  for($i=0;$i -lt 8;$i++){
   try{Write-SRAtomic $dest $js;return}catch [IO.IOException]{Start-Sleep -Milliseconds 60}
  }
  throw 'Run status file unavailable.'
 }catch{
  if($Link -or $Stage -eq 'ATTACH_CHROME'){throw 'Unable to publish the local review page. No approval was recorded.'}
 }
}
function Confirm-StudioPlan([string]$Message,$Directory,$Plan){
 $rows=@(foreach($op in $Plan.ops){@{module=[string]$op.module;name=[string]$op.name;operation=[string]$op.operation;status=[string]$op.status}})
 $approval=@{message=$Message;rows=$rows;token=[guid]::NewGuid().ToString('N')}
 $answer=Show-SRResolution $approval $Directory -Approval
 return ($null -ne $answer -and $answer.approve -eq $true)
}

function Show-SRResolution($Data,$Directory,[switch]$Approval){
    $listener=$null
    $page=@'
<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Resolve workbook references</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#f1f5f8;color:#172f43;font:15px/1.45 system-ui}main,footer>div{max-width:940px;margin:auto;padding:16px}header{background:#173753;color:white;padding:20px}h1,h2,p{margin:4px 0 10px}h1{font-size:24px}h2{font-size:17px}article{background:white;border-radius:10px;border:1px solid #cddbe4;padding:16px;margin:12px 0}input,select,button{padding:10px;font:inherit;border:1px solid #a6bbc9;border-radius:6px;background:white;color:inherit;max-width:100%}input,select{width:100%;margin:4px 0}small{color:#39617c;overflow-wrap:anywhere}button{cursor:pointer}#apply{background:#006d71;color:white}footer{position:sticky;bottom:0;background:white;box-shadow:0 -2px 8px #18395218}footer>div{display:flex;gap:8px;align-items:center;flex-wrap:wrap}#status{flex:1}article:has(select:invalid){border-left:4px solid #b87500}
</style>
<header><h1>Resolve workbook references</h1><div id="target"></div></header>
<main><p>New screening sets use All for missing or blank organization fields. Existing selections are preserved on update. Correct unmatched values using the list for that field. Hold an unresolved set until all questions can be assigned. No partial set will be written. Empty sets and unresolved branches cannot be saved. A new question adds its workbook definition to the Create plan. Review any remembered choices. Nothing is saved to SmartRecruiters on this page.</p>
<button id="repeat">Copy choices to unanswered identical questions</button> <button id="skip">Hold sets with unanswered questions</button>
<div id="rows"></div></main><footer><div><span id="status" role="status"></span><button id="cancel">Cancel run</button><button id="apply">Review plan</button></div></footer>
<script>
const data=JSON.parse(new TextDecoder().decode(Uint8Array.from(atob('__DATA__'),c=>c.charCodeAt(0))));
const by=id=>document.getElementById(id), fields=[];let loading=true;
by('target').textContent=data.mode+' / '+data.target;
function el(tag,parent,text){const n=document.createElement(tag);n.textContent=text;parent.append(n);return n}
function progress(){if(loading)return;by('status').textContent=fields.filter(x=>!x.s.value).length+' unanswered / '+new Set(fields.filter(x=>x.s.value==='skip').map(x=>x.t.set)).size+' skipped items'}
for(const [n,t] of data.tasks.entries()){
 const a=el('article',by('rows'),'');el('small',a,t.uses?.length>1?'One decision for all '+t.uses.length+' assignments. '+t.uses.map(u=>u.set+' / '+u.sheet+' row '+u.row).join(' | '):t.sheet+' / Row '+t.row+' / '+t.set);el('h2',a,t.kind+' - '+t.title);
 if(t.workbookNames?.length)el('small',a,'Screening Questions worksheet / '+t.workbookNames.join(' / '));
 const search=el('input',a,'');search.placeholder='Search by name, wording, code or ID';search.setAttribute('aria-label',search.placeholder);
 const s=el('select',a,'');s.required=true;s.setAttribute('aria-label',t.title);
 const info=el('small',a,'');
 const opts=[];let expanded=false;
 function add(id,x,prefix){const text=prefix+x.name+' / '+(x.label||'')+' / '+(x.type||'')+' '+(x.id||'');opts.push([id,text,text.normalize('NFKC').toLowerCase()])}
 if(t.options)t.options.forEach((x,i)=>add('org:'+i,x,''));
 else{
  t.allowCreate.forEach(i=>add('new:'+i,data.creates[i],'Create from row '+data.creates[i].row+' / '));
  for(const i of new Set([...t.existing,...t.suggestions]))add('live:'+i,data.catalog[i],t.existing.includes(i)?'In existing set / ':t.suggestions.includes(i)?'Suggested / ':'');
 }
 function expand(){
  if(expanded||t.options)return;
  expanded=true;
  const shown=new Set([...t.existing,...t.suggestions]);
  data.catalog.forEach((x,i)=>{if(!shown.has(i))add('live:'+i,x,'')});
  draw(s.value);
 }
 s.onfocus=expand;s.onpointerdown=expand;
 function draw(v){if(v?.startsWith('live:')&&!expanded&&!opts.some(x=>x[0]===v))expand();s.replaceChildren(new Option('Choose a record',''),new Option(t.kind==='Question'?'Skip entire set':'Skip entire item','skip'));
  const terms=search.value.normalize('NFKC').trim().toLowerCase().split(/\s+/),list=document.createDocumentFragment();
  for(const [id,text,index] of opts)if(id===v||terms.every(k=>index.includes(k)))list.append(new Option(text,id));
  s.append(list);
  s.value=v||'';info.textContent=s.value?s.selectedOptions[0].textContent:'';progress()}
 search.oninput=()=>{expand();draw(s.value)};s.onchange=()=>draw(s.value);
 fields.push({s,t,draw});draw(data.saved?.[n]);
}
loading=false;by('repeat').onclick=()=>{for(const x of fields)if(!x.s.value&&!x.t.options){const v=new Set(fields.filter(y=>!y.t.options&&x.t.title===y.t.title&&y.s.value.startsWith('live:')).map(y=>y.s.value));if(v.size===1)x.draw([...v][0])}};
by('skip').onclick=()=>fields.forEach(x=>{if(!x.s.value&&x.t.kind==='Question')x.draw('skip')});
async function send(cancel){
 const empty=fields.find(x=>!x.s.value);if(!cancel&&empty){empty.s.reportValidity();return}
 by('apply').disabled=by('cancel').disabled=true;
 try{const r=await fetch(location.pathname,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({cancel,choices:fields.map(x=>x.s.value)})});
 if(!r.ok)throw Error('Selection rejected. Check the choices.');
 document.querySelector('main').hidden=true;by('status').textContent=cancel?'Run cancelled.':'Returned to PAD. Check the plan before approving.';if(history.length>1)history.back()}
 catch(e){by('status').textContent=e.message;by('apply').disabled=by('cancel').disabled=false}
}
by('apply').onclick=()=>send(false);by('cancel').onclick=()=>send(true);progress();
</script></html>
'@
    if($Approval){
        $page=@'
<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>● Action needed · Review changes</title>
<style>body{background:#131416;color:#f6f6fa;font:16px/1.5 system-ui;margin:32px auto;max-width:960px;padding:0 22px}h1{color:#ffcf22}p{white-space:pre-wrap}td,th{padding:9px;border-bottom:1px solid #464649;text-align:left;overflow-wrap:anywhere}table{width:100%}footer{position:sticky;bottom:0;background:#1f2023;padding:18px}button{margin:10px 12px 0 0;padding:12px 18px;background:#343538;color:white;border:0;border-radius:6px;font-weight:bold}#yes{background:#ffcf22;color:#171717}button:disabled{opacity:.45}label{display:block}</style>
<h1>Review proposed changes</h1><p id="summary"></p><table><thead><tr><th>Module</th><th>Record</th><th>Operation</th><th>Status</th></tr></thead><tbody id="rows"></tbody></table>
<footer><label><input type="checkbox" id="confirm" autocomplete="off"> I checked the target and authorize the eligible changes in this plan.</label>
<button id="no">Decline</button><button disabled id="yes">Approve changes</button><p id="status" role="status"></p></footer>
<script>
const data=JSON.parse(new TextDecoder().decode(Uint8Array.from(atob('__DATA__'),c=>c.charCodeAt(0))));
const el=id=>document.getElementById(id);
el('summary').textContent=data.message;
for(const row of data.rows){const tr=document.createElement('tr');for(const k of ['module','name','operation','status']){const td=document.createElement('td');td.textContent=row[k];tr.append(td)}el('rows').append(tr)}
let sent=false;el('confirm').checked=false;
el('confirm').onchange=()=>el('yes').disabled=sent||!el('confirm').checked;
async function decide(approve){
 if(sent||(approve&&!el('confirm').checked))return;
 sent=true;el('yes').disabled=el('no').disabled=el('confirm').disabled=true;
 try{const response=await fetch(location.pathname,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({approve,token:data.token})});
 if(!response.ok||!(await response.json()).ok)throw Error();
 el('status').textContent='Decision received. Return to run.html to track the result.';if(history.length>1)history.back()}
 catch{el('status').textContent='Decision status unknown or expired. Check run.html and the checkpoint. Do not submit again.'}
}
el('yes').onclick=()=>decide(true);el('no').onclick=()=>decide(false);
</script></html>

'@
    }
    $json=ConvertTo-Json -InputObject $Data -Compress -Depth 20
    $html=$page.Replace('__DATA__',[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($json)))
    try{
        $listener=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
        $listener.Start(8);$port=([Net.IPEndPoint]$listener.LocalEndpoint).Port
        $authority='127.0.0.1:'+$port;$route='/run/'+[Guid]::NewGuid().ToString('N')
        $deadline=[DateTime]::UtcNow.AddMinutes(15)
        if(![IO.File]::Exists((Join-Path $Directory 'run.html'))){throw 'Run monitor missing. No approval recorded.'}
        $stage=if($Approval){'APPROVAL'}else{'RESOLVE'}
        $detail=if($Approval){'Review the target and eligible changes. Waiting for an explicit decision.'}else{[string]$Data.tasks.Count+' workbook choices need review.'}
        Set-SRRunStatus $Directory $stage $detail ('http://'+$authority+$route) $deadline.ToString('o')
        while([DateTime]::UtcNow -lt $deadline){
            if(!$listener.Pending()){Start-Sleep -Milliseconds 100;continue}
            $client=$listener.AcceptTcpClient();$stream=$null
            try {
                $client.ReceiveTimeout=1500;$client.SendTimeout=1500;$stream=$client.GetStream()
                $request=Read-SRDirectRequest $stream $authority $route
                if($request.status -ne 200){Send-SRDirectResponse $stream $request.status 'application/json' '{"ok":false,"message":"Invalid local request."}';continue}
                if($request.method -eq 'GET'){Send-SRDirectResponse $stream 200 'text/html' $html;continue}
                try{
                    $obj=ConvertFrom-Json -InputObject $request.body -ErrorAction Stop
                    if([datetime]::UtcNow -ge $deadline){throw 'Decision expired.'}
                    if($Approval){
                        if($obj.approve -isnot [bool] -or $obj.token -isnot [string] -or $obj.token -cne $Data.token){throw 'Invalid approval.'}
                    }else{
                    if($obj.cancel -is [bool] -and $obj.cancel){Send-SRDirectResponse $stream 200 'application/json' '{"ok":true}';return $null}
                    if($obj.choices -isnot [Array] -or $obj.choices.Count -ne $Data.tasks.Count){throw 'Missing choices.'}
                    foreach($v in $obj.choices){if($v -isnot [string] -or $v -cnotmatch '^(skip|(new|live|org):[0-9]+)$'){throw 'Invalid selection.'}}
                    }
                }catch{
                    $message=ConvertTo-Json -InputObject @{ok=$false;message='Invalid or expired decision.'} -Compress
                    Send-SRDirectResponse $stream 400 'application/json' $message;continue
                }
                Send-SRDirectResponse $stream 200 'application/json' '{"ok":true}'
                return $obj
            }catch{
                if($stream){try{Send-SRDirectResponse $stream 400 'application/json' '{"ok":false,"message":"Incomplete or invalid request."}'}catch{}}
            }finally{if($stream){$stream.Dispose()};$client.Close()}
        }
        return $null
    }finally{if($listener){$listener.Stop()};Set-SRRunStatus $Directory 'RESUMING' 'Checking the decision and saved plan.'}
}

function Start-SRSetReview($Frame){
    if($Frame.followup -or $Frame.phase -cne 'EXECUTE' -or $Frame.settings.mode -cne 'Update' -or !$Frame.settings.localPreflight -or $Frame.settings.modules -notcontains 'question_sets' -or $Frame.settings.modules -notcontains 'screening_questions'){return $false}
    $dir=$Frame.runDir
    $full=Expand-SRContext $Frame
    if(!$full.approvedFingerprint -or $full.plan.fingerprint -cne $full.approvedFingerprint -or $full.cursor -ne @($full.plan.ops).Count -or $Frame.trace.Count -or $Frame.reconcile){throw 'Incomplete first pass. No follow-up authorized.'}
    $held=@($full.plan.ops|Where-Object{$_.module -ceq 'question_sets' -and $_.code -ceq 'ASSIGNMENT_ID_MISMATCH'})
    if(!$held.Count){return $false}
    $report=Get-SRReport $dir $full
    $changed=@($report.records|Where-Object{$_.module -ceq 'screening_questions' -and $_.status -cin @('UPDATED_VERIFIED','RECONCILED_VERIFIED') -and $_.recordId})
    if(!$changed.Count){return $false}
    $targets=@()
    foreach($op in $held){
        $existing=@($full.inventory.sets|Where-Object{$_.name -ceq $op.name})
        if($existing.Count -ne 1 -or !$existing[0].id){continue}
        $links=@()
        foreach($row in $changed){
            $linked=@($op.object.assignments|Where-Object{$_.data.title -ceq $row.name -or ($_.data.recordId -and $_.data.recordId -ceq $row.recordId)})
            if($linked.Count){$links+=@{id=$row.recordId;name=$row.name}}
        }
        if($links.Count){$targets+=@{key=$op.key;name=$op.name;id=$existing[0].id;links=$links}}
    }
    if(!$targets.Count){return $false}
    $source=@(Get-ChildItem -LiteralPath $dir -File -Filter 'input-*'|Where-Object{$_.Extension -in @('.xlsx','.xlsm')})
    if($source.Count -ne 1 -or (Get-FileHash -LiteralPath $source[0].FullName -Algorithm SHA256).Hash -ine $full.plan.workbookFingerprint){throw 'The original workbook is missing or changed. Existing saves are preserved.'}
    $book=Read-SRWorkbook $source[0].FullName -SkipDocuments -SelectedModules @('question_sets','screening_questions') -QuestionSheetsOnly:([bool]$full.settings.policy.questionTabsOnly)
    if($book.fingerprint -ine $full.plan.workbookFingerprint){throw 'Workbook changed during set refresh.'}
    $next=[pscustomobject]@{version=$full.version;phase='DISCOVER';runId=$full.runId;runDir=$dir;settings=$full.settings;workerId=$full.workerId;trace=@();cursor=0;approvedFingerprint='';startedAt=$full.startedAt;reconcile=$false;workbook=$book;followup=@{targets=$targets;previous=$full.plan.fingerprint;sha=$book.fingerprint}}
    Write-SRAtomic (Join-Path $dir 'plan-initial.json') (ConvertTo-Json -InputObject $full.plan -Depth 100)
    Write-SRAtomic (Join-Path $dir 'report-initial.json') (ConvertTo-Json -InputObject $report -Depth 100)
    Save-SRContext $next
    Write-SRAtomic (Join-Path $dir 'transport-context-required.flag') $full.runId
    Save-SRCheckpoint $next
    Exit-SRTenantLock $full
    return $true
}
function Assert-SRSetReview($Frame){
    if(!$Frame.followup){return}
    if($Frame.settings.mode -cne 'Update' -or $Frame.approvedFingerprint -or $Frame.cursor -ne 0){throw 'A refreshed set plan needs separate approval.'}
    if($Frame.phase -eq 'RESOLVE'){return}
    if($Frame.plan.workbookFingerprint -ine $Frame.followup.sha -or @($Frame.plan.ops).Count -ne @($Frame.followup.targets).Count){throw 'Follow-up workbook or row count changed.'}
    foreach($t in $Frame.followup.targets){
        $op=@($Frame.plan.ops|Where-Object{$_.key -ceq $t.key -and $_.name -ceq $t.name -and $_.module -ceq 'question_sets'})
        if($op.Count -ne 1){throw 'Unexpected follow-up target.'}
        if($op[0].status -ne 'READY'){continue}
        if($op[0].operation -cne 'UPDATE' -or $op[0].baseline.id -cne $t.id){throw 'Changed set identity. No second pass.'}
        foreach($link in $t.links){
            if(@($op[0].expected.questionAssignments|Where-Object{$_.id -ceq $link.id}).Count -ne 1){throw 'Verified question missing from refreshed plan.'}
        }
    }
}

function Invoke-SRProcessTick([string]$TickB64,[string]$DashboardTemplate,$Decoded=$null) {
    $tick=if($null -ne $Decoded){$Decoded}else{ConvertFrom-SRB64 $TickB64};$frame=$tick.frame;$dir=$frame.runDir
    $now=[DateTime]::UtcNow.ToString('o')
    if($tick.kind -eq 'NEED_CONTEXT'){return @{status='CONTINUE';frameB64=(ConvertTo-SRB64 (Expand-SRContext $frame))}}
    if($frame.settings.publicApi){
        $disk=Read-SRHead (Join-Path $dir 'checkpoint.json')
        if($disk.runId -cne $frame.runId -or $disk.cursor -ne $frame.cursor -or (ConvertTo-Json -InputObject $disk.settings -Depth 30 -Compress) -cne (ConvertTo-Json -InputObject $frame.settings -Depth 30 -Compress)){throw 'Public API run settings differ from the saved checkpoint.'}
        if($disk.phase -eq 'EXECUTE' -and ($frame.phase -ne 'EXECUTE' -or $disk.approvedFingerprint -cne $frame.approvedFingerprint)){throw 'Public API approval differs from the saved checkpoint.'}
    }
    if($tick.kind -eq 'APPROVAL'){Assert-SRSetReview $frame;Save-SRContext $frame;Save-SRCheckpoint $frame}
    if($frame.phase -eq 'EXECUTE'){Enter-SRTenantLock $frame}
    switch($tick.kind){
        'REQUEST' {
            if($tick.request.write){Enter-SRTenantLock $frame;Add-SRJournal $dir @{at=$now;event='WRITE_INTENT';cursor=$frame.cursor;request=$tick.request}}
            $entry=[pscustomobject]@{request=$tick.request;response=$null;nonce=[Guid]::NewGuid().ToString('N')};$frame.trace=@($frame.trace)+@($entry)
            Save-SRCheckpoint $frame
            if($tick.request.transport -ceq 'public'){
                Set-SRRunStatus $dir $(if($tick.request.write){'PUBLIC_WRITE'}else{'PUBLIC_READ'}) ([string]$tick.request.tag)
                $apiClock=[Diagnostics.Stopwatch]::StartNew()
                $response=Invoke-SRPublicPending $frame $tick.request
                try{Add-SRJournal $dir @{event='API_TIMING';tag=$tick.request.tag;elapsedMs=$apiClock.ElapsedMilliseconds;at=[datetime]::UtcNow.ToString('o')}}catch{}
                return Invoke-SRCompleteRequest (ConvertTo-SRB64 (Get-SRCompact $frame)) (ConvertTo-SRB64 $response)
            }
            if($null -ne $Decoded){return @{status='REQUEST';transport=$tick.request.transport;frameB64='';requestB64=''}}
            return @{status='REQUEST';transport=$tick.request.transport;requestB64=(ConvertTo-SRB64 $tick.request);frameB64=(ConvertTo-SRB64 (Get-SRCompact $frame));runId=$frame.runId;objectKey=if($frame.objectKey){$frame.objectKey}elseif($frame.plan){$frame.plan.ops[$frame.cursor].key}else{'discovery'}}
        }
        'APPROVAL' {
            if($frame.phase -eq 'RESOLVE'){
                $data=$frame.resolution
                $identity=ConvertTo-Json -InputObject @($frame.settings.tenantId,$frame.settings.target.label,$data.book,$data.tasks,$data.catalog,$data.creates) -Depth 20 -Compress
                $key=([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($identity)))).Replace('-','')
                $cache=Join-Path (Split-Path $dir -Parent) ('choices-'+$key+'.json')
                if(Test-Path -LiteralPath $cache){
                    try{$old=Get-Content -LiteralPath $cache -Raw -Encoding UTF8|ConvertFrom-Json;Set-SRProperty $data 'saved' @($old.choices)}catch{}
                }
                $resolutionClock=[Diagnostics.Stopwatch]::StartNew()
                $decision=Show-SRResolution $data $dir
                Add-SRJournal $dir @{at=[DateTime]::UtcNow.ToString('o');event='RESOLUTION_WAIT';elapsedMs=$resolutionClock.ElapsedMilliseconds}
                if(!$decision){if($frame.settings.publicApi){Remove-SRPublicCredential $frame};return @{status='CANCELLED';message='Resolution cancelled or timed out. No writes.';runDir=$dir}}
                Set-SRProperty $frame 'choices' @($decision.choices)
                $remember=@($decision.choices|ForEach-Object{if($_ -cmatch '^live:'){$_}else{''}})
                Write-SRAtomic $cache (ConvertTo-Json -InputObject @{choices=$remember} -Compress)
                Save-SRContext $frame
                Save-SRCheckpoint $frame
                Write-SRAtomic (Join-Path $dir 'transport-context-required.flag') $frame.runId
                return @{status='CONTINUE';frameB64='';runDir=$dir}
            }
            if($frame.followup){
                $report=Get-SRReport $dir $frame
                foreach($op in $frame.plan.ops){
                    $rows=@($report.records|Where-Object{$_.key -ceq $op.key})
                    if($rows.Count -ne 1){throw 'Could not match an original review row.'}
                    $item=$rows[0]
                    $item.status=if($op.status -eq 'READY'){'PENDING'}else{$op.status}
                    $item.code=$op.code;$item.message=$op.message;$item.details=$op.report
                    Set-SRProperty $item.normalized 'expected' $op.expected
                }
                Set-SRProperty $report 'reviewStage' 'Dependent sets after verified question updates'
                Write-SRAtomic (Join-Path $dir 'report.json') (ConvertTo-Json -InputObject $report -Depth 100 -Compress)
            }
            $studio=$null;$nativePlan=$frame.plan
            $nativeReady=@($nativePlan.ops|Where-Object status -eq 'READY').Count
            if($frame.settings.policy.studio -and !$frame.followup){
                if($frame.phase -cne 'APPROVAL' -or $disk.phase -eq 'EXECUTE'){throw 'Unexpected API approval phase.'}
                if(Test-Path -LiteralPath (Join-Path $dir 'studio-run.txt')){throw 'Inspect the prior API checkpoint.'}
                $studio=New-StudioPreview $frame
                $preview=$nativePlan.PSObject.Copy()
                $preview.ops=@($nativePlan.ops)+@($studio.ops)
                Set-SRProperty $preview 'moduleChecks' (@($nativePlan.moduleChecks)+@($studio.checks))
                Set-SRProperty $preview 'studioDigest' $studio.digest
                Set-SRProperty $preview 'preflightOnly' $false
                $frame.plan=$preview
                if(Test-Path -LiteralPath (Join-Path $dir 'report.json')){throw 'An existing preview needs a fresh run.'}
            }
            Write-SRReport $frame $null $DashboardTemplate
            $planFile=Join-Path $dir 'plan.json';Write-SRAtomic $planFile (ConvertTo-Json -InputObject $frame.plan -Depth 100)
            Set-SRRunStatus $dir 'PROCESS_TICK' 'Plan prepared. Checking eligibility and verification requirements.'
            if($frame.plan.preflightOnly -or $frame.settings.mode -eq 'Analyze' -or @($frame.plan.ops|Where-Object{$_.status -eq 'READY'}).Count -eq 0){$frame.phase='COMPLETE';if($frame.settings.publicApi){Remove-SRPublicCredential $frame};Write-SRReport $frame $null $DashboardTemplate -Final;Save-SRCheckpoint $frame
                $summaryStatus=if($frame.plan.preflightOnly){'CHECK WORKBOOK - see module and row details. No writes'}elseif($frame.settings.mode -eq 'Analyze'){'ANALYSIS ONLY - no writes'}else{'NO WRITES - no eligible operations'}
                $counts=@($frame.plan.ops | Group-Object status | ForEach-Object {
                    $label=if($frame.settings.mode -eq 'Analyze' -and $_.Name -eq 'READY'){'PLANNED'}else{$_.Name}
                    $label+' '+$_.Count
                })
                foreach($check in $frame.plan.moduleChecks){
                    if($check.total -eq 0){$counts+=([string]$check.module+' EMPTY')}
                }
                if($frame.followup){$summaryStatus='FINISHED / Questions saved earlier. No additional set writes'}
                if($counts.Count){$summaryStatus+=' / '+($counts -join ', ')}
                return @{status=$summaryStatus;runDir=$dir}
            }
            if($frame.settings.mode -cnotin @('Create','Update') -or ($nativeReady -and !$nativePlan.fingerprint)){throw 'Missing operation or plan identity.'}
            foreach($op in @($nativePlan.ops|Where-Object{$_.status -eq 'READY'})){
                if($op.operation -cne $frame.settings.mode.ToUpperInvariant() -or $op.module -cnotin $frame.settings.modules){throw 'Plan contains a different operation or module.'}
            }
            $counts=($frame.plan.ops|Group-Object status|ForEach-Object{$_.Name+': '+$_.Count}) -join [Environment]::NewLine
            $message='Review dashboard and plan.json before approval.'+[Environment]::NewLine+'Target: '+$(if($frame.settings.target.label){$frame.settings.target.label}else{$frame.settings.tenantId})+[Environment]::NewLine+'Mode: '+$frame.settings.mode+[Environment]::NewLine+$counts+[Environment]::NewLine+'Approve this complete batch, including activation of sets explicitly marked Active = Yes after inactive readback?' 
            $assumed=@($frame.plan.ops|Where-Object {$_.status -eq 'READY'}|ForEach-Object {$_.object.decisions}|Where-Object {$_.action -eq 'QUESTION_DEFAULT'})
            if($assumed.Count){$message+=[Environment]::NewLine+'Workbook defaults used on eligible questions. Check the dashboard before approving.'+[Environment]::NewLine+(@($assumed|Group-Object field,choice|ForEach-Object {$_.Name+' ('+$_.Count+')'}) -join [Environment]::NewLine)}
            if($frame.followup){$message='SECOND REVIEW. Earlier question changes are saved. Check the refreshed assignments, criteria and active state. Only the listed sets can be updated.'+[Environment]::NewLine+(@($frame.plan.ops|Where-Object{$_.status -eq 'READY'}|ForEach-Object{$_.name+' ['+$_.baseline.id+']'}) -join [Environment]::NewLine)+[Environment]::NewLine+$message}
            $drafts=@($frame.plan.ops|Where-Object{$_.module -eq 'question_sets' -and $_.status -eq 'READY' -and $_.notices.category -contains 'INACTIVE_ORG_OVERLAP'})
            if($drafts.Count){$message+=[Environment]::NewLine+'Overlapping sets to save INACTIVE only: '+$drafts.Count}
            $defaults=@($frame.plan.ops|Where-Object{$_.module -eq 'question_sets' -and $_.status -eq 'READY'}|ForEach-Object{$_.object.decisions}|Where-Object{$_.action -eq 'DEFAULT_ALL'}|ForEach-Object{$_.col.Substring(4)}|Sort-Object -Unique)
            if($defaults.Count){$message+=[Environment]::NewLine+'New sets use All where blank or absent for these fields: '+($defaults -join ', ')}
            if(@($frame.plan.ops|Where-Object{$_.module -eq 'access_groups' -and $_.status -eq 'READY'}).Count -gt 0){$message+=[Environment]::NewLine+[Environment]::NewLine+'Access Groups: actual restricted-group creation or update, using independently retrieved complete criteria. Existing access criteria may change. No unrestricted groups or automatic retry of uncertain saves. Approve these exact changes?'}
            if(@($frame.plan.ops|Where-Object{$_.module -eq 'communication_templates' -and $_.status -eq 'READY'}).Count -gt 0){$message+=[Environment]::NewLine+[Environment]::NewLine+'Communication Templates: generic single-language email templates. Check subject, content and organization criteria. Update retains the existing criteria. No email will be sent.'}
            if(@($frame.plan.ops|Where-Object{$_.code -eq 'ASSIGNMENT_ID_MISMATCH'}).Count){
                $message+=[Environment]::NewLine+'Affected sets are held. After verified wording updates, linked sets will be checked again for separate approval.'
            }
            if($studio){
                $message+=[Environment]::NewLine+'Includes API Bulk rows marked pending and any listed field activations. API rows execute first. Later failures cannot undo earlier saves.'
                $message+=[Environment]::NewLine+(@($studio.ops|Where-Object status -eq 'READY'|Group-Object module,operation|ForEach-Object{$_.Name+' '+$_.Count}) -join [Environment]::NewLine)
            }
            $approvalClock=[Diagnostics.Stopwatch]::StartNew()
            if($frame.settings.policy.apiIdentifier){$message+=[Environment]::NewLine+'Authenticated API company '+$frame.settings.policy.apiIdentifier}
            if(!(Confirm-StudioPlan $message $dir $frame.plan)){
                if($studio){Stop-StudioPlan $frame $DashboardTemplate 'CANCELLED';$frame.phase='COMPLETE';Save-SRCheckpoint $frame}
                if($frame.followup){
                    $report=Get-SRReport $dir $frame
                    foreach($row in $report.records){if($row.status -eq 'PENDING'){$row.status='CANCELLED';$row.message='Second approval declined. No set update sent.'}}
                    Write-SRAtomic (Join-Path $dir 'report.json') (ConvertTo-Json -InputObject $report -Depth 100 -Compress)
                    $frame.phase='COMPLETE';Save-SRCheckpoint $frame;Write-SRReport $frame $null $DashboardTemplate -Final
                }
                if($frame.settings.publicApi){Remove-SRPublicCredential $frame};return @{status='CANCELLED';runDir=$dir}}
            $approvedAt=[DateTime]::UtcNow.ToString('o');$approvalClock.Stop()
            if($studio){
                $frame.plan=$nativePlan
                Add-SRJournal $dir @{at=$approvedAt;event='STUDIO_APPROVED';digest=$studio.digest;native=$nativePlan.fingerprint;waitMs=$approvalClock.ElapsedMilliseconds}
                try{Invoke-StudioBatch $frame $studio $DashboardTemplate}
                catch{
                    Add-SRJournal $dir @{at=[datetime]::UtcNow.ToString('o');event='STUDIO_STOP';reason=$_.Exception.Message}
                    Stop-StudioPlan $frame $DashboardTemplate 'Stopped. Inspect the API Bulk checkpoint and reconcile any pending intent before a fresh preview.' $studio
                    Remove-SRPublicCredential $frame
                    return @{status='HALTED / Inspect API Bulk checkpoint before any new run';runDir=$dir}
                }
                if(!$nativeReady){
                    $frame.phase='COMPLETE';Save-SRCheckpoint $frame;Write-SRReport $frame $null $DashboardTemplate -Final
                    Remove-SRPublicCredential $frame
                    $summary=Get-SRReport $dir $frame
                    return @{status=('FINISHED / '+(@($summary.records|Group-Object status|ForEach-Object{$_.Name+' '+$_.Count}) -join ', '));runDir=$dir}
                }
            }
            Enter-SRTenantLock $frame;$frame.approvedFingerprint=$frame.plan.fingerprint;$frame.phase='EXECUTE';$frame.cursor=0;$frame.trace=@();$frame.reconcile=$false
            $frame|Add-Member -NotePropertyName objectStartedAt -NotePropertyValue ([DateTime]::UtcNow.ToString('o')) -Force
            Add-SRJournal $dir @{at=$approvedAt;event='BATCH_APPROVED';waitMs=$approvalClock.ElapsedMilliseconds;fingerprint=$frame.plan.fingerprint;tenant=$frame.settings.tenantId}
        }
        'OUTCOME' {
            $out=$tick.outcome;if($frame.objectStartedAt){$out|Add-Member -NotePropertyName elapsedMs -NotePropertyValue (([DateTime]::UtcNow-(ConvertTo-SRUtc $frame.objectStartedAt)).TotalMilliseconds) -Force};Add-SRJournal $dir @{at=$now;event='OUTCOME';outcome=$out}
            Write-SRReport $frame $out $DashboardTemplate
            if($out.halt -or $out.status -eq 'WRITE_UNCONFIRMED'){Save-SRCheckpoint $frame;if($frame.settings.publicApi){Remove-SRPublicCredential $frame};return @{status='HALTED';message=$out.message;runDir=$dir}}
            if($out.record -and $out.status -in @('CREATED_VERIFIED','UPDATED_VERIFIED','RECONCILED_VERIFIED') -and $out.module -in @('screening_questions','job_specific_questions')){Add-Content -LiteralPath (Join-Path $dir 'verified-questions.jsonl') -Value (ConvertTo-Json -InputObject $out.record -Depth 50 -Compress) -Encoding UTF8;if($frame.inventory){$frame.inventory.questions=@($frame.inventory.questions|Where-Object{$_.id -ne $out.recordId})+@($out.record)}}
            $frame.cursor++;$frame.trace=@();$frame.reconcile=$false;$frame|Add-Member -NotePropertyName objectStartedAt -NotePropertyValue ([DateTime]::UtcNow.ToString('o')) -Force
        }
        'COMPLETE' {
            if(Start-SRSetReview $frame){return @{status='CONTINUE';frameB64='';runDir=$dir}}
            $frame.phase='COMPLETE';if($frame.settings.publicApi){Remove-SRPublicCredential $frame};Write-SRReport $frame $null $DashboardTemplate -Final;Save-SRCheckpoint $frame;Exit-SRTenantLock $frame
            $snapshot=Get-Content -LiteralPath (Join-Path $dir 'report.json') -Raw -Encoding UTF8 | ConvertFrom-Json
            $counts=($snapshot.records|Group-Object status|ForEach-Object{$_.Name+' '+$_.Count}) -join ', '
            return @{status=('FINISHED / '+$counts);runDir=$dir}}
        default {
            Add-SRJournal $dir @{at=$now;event='ERROR';error=$tick.error}
            if($frame.phase -eq 'EXECUTE'){$full=Expand-SRContext $frame;$op=@($full.plan.ops)[$frame.cursor];if($op){$hadWrite=@($frame.trace|Where-Object{$_.request.write}).Count -gt 0;$out=@{key=$op.key;module=$op.module;name=$op.name;status=if($hadWrite){'WRITE_UNCONFIRMED'}else{'VALIDATION_FAILED'};code=$tick.error.code;message=$tick.error.message;halt=$true};Add-SRJournal $dir @{at=$now;event='OUTCOME';outcome=$out};Write-SRReport $frame $out $DashboardTemplate;Save-SRCheckpoint $frame}}
            if($frame.settings.publicApi){Remove-SRPublicCredential $frame};return @{status='HALTED';message=$tick.error.message;runDir=$dir}
        }
    }
    Save-SRCheckpoint $frame
    if($null -ne $Decoded){return @{status='CONTINUE';frameB64='';runDir=$dir}}
    return @{status='CONTINUE';frameB64=(ConvertTo-SRB64 (Get-SRCompact $frame));runDir=$dir}
}
function Invoke-SRCompleteRequest([string]$FrameB64,[string]$ResponseB64,$DecodedFrame=$null) {
    $frame=if($null -ne $DecodedFrame){$DecodedFrame}else{ConvertFrom-SRB64 $FrameB64};$response=ConvertFrom-SRB64 $ResponseB64;$last=@($frame.trace)[-1]
    if($frame.phase -eq 'EXECUTE'){Enter-SRTenantLock $frame}
    $guard=[IO.File]::Open((Join-Path $frame.runDir 'checkpoint.guard'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try {
    $disk=Read-SRHead (Join-Path $frame.runDir 'checkpoint.json');$pending=@($disk.trace)[-1];if($disk.cursor -ne $frame.cursor -or $pending.nonce -ne $last.nonce -or $null -ne $pending.response){throw 'Stale or already consumed request receipt. No state overwritten.'}
    if($null -ne $last.response){throw 'Refusing to overwrite an existing request receipt.'};$last.response=$response
    Add-SRJournal $frame.runDir @{at=[DateTime]::UtcNow.ToString('o');event='REQUEST_RECEIPT';tag=$last.request.tag;http=$response.status;write=$last.request.write}
    Save-SRCheckpoint $frame
    if($null -ne $DecodedFrame){return @{status='CONTINUE';frameB64=''}}
    return @{status='CONTINUE';frameB64=(ConvertTo-SRB64 (Get-SRCompact $frame))}
    }finally{$guard.Dispose()}
}

# Public API adapter for the existing PAD checkpoint dispatcher. No credentials in browser or PAD output.
function New-SRPublicCredential($InputObject) {
    if($InputObject.authMode -ceq 'oauth'){
        if($InputObject.clientId -isnot [string] -or $InputObject.clientSecret -isnot [string] -or !$InputObject.clientId.Trim() -or !$InputObject.clientSecret.Trim() -or $InputObject.clientId.Length -gt 1024 -or $InputObject.clientSecret.Length -gt 4096){throw 'Enter OAuth client ID and client secret.'}
        return @{mode='oauth';clientId=$InputObject.clientId;secret=$InputObject.clientSecret;token='';tokenExpiry='';expires=[DateTime]::UtcNow.AddHours(4).ToString('o')}
    }
    if($InputObject.authMode -ceq 'key'){
        if($InputObject.apiKey -isnot [string] -or $InputObject.apiKey.Length -lt 16 -or $InputObject.apiKey.Length -gt 1024 -or $InputObject.apiKey -match '[\x00-\x20\x7f]'){throw 'Enter a valid API key.'}
        return @{mode='key';secret=$InputObject.apiKey;expires=[DateTime]::UtcNow.AddHours(4).ToString('o')}
    }
    throw 'Choose OAuth or API key.'
}
function Invoke-SRPublicHttp([string]$Method,[string]$Path,$Headers,$Body,[string]$ContentType='application/json'){
    # Only documented paths on the fixed HTTPS origin. Redirects are forbidden.
    $id='[A-Za-z0-9_-]{1,100}'
    $base='/configuration/job-properties'
    $read=$Method -ceq 'GET' -and $Path -cmatch '^/configuration/(company|departments(?:/[A-Za-z0-9_-]+)?|hiring-processes(?:/[A-Za-z0-9_-]+)?|access-groups(?:/[A-Za-z0-9_.~-]+)?|job-properties(?:/[A-Za-z0-9_.~-]+(?:/values)?)?)(?:\?pageSize=\d{1,4}(?:&pageId=[A-Za-z0-9_.~%+-]{1,6144})?)?$'
    if($Method -ceq 'GET' -and $Path -ceq '/configuration/job-ad-fields'){$read=$true}
    $post=$Method -ceq 'POST' -and ($Path -cin @('/identity/oauth/token','/configuration/access-groups','/configuration/departments',$base) -or $Path -cmatch "^$base/$id/values$" )
    $put=$Method -ceq 'PUT' -and ($Path -cmatch '^/configuration/access-groups/[A-Za-z0-9_.~-]+$' -or $Path -cmatch "^$base/$id/activation$")
    $patch=$Method -ceq 'PATCH' -and $Path -cmatch "^$base/$id(/values/$id)?$"
    $candidate='/configuration/candidate-properties'
    if($Method -ceq 'GET'){
        if($Path -ceq '/configuration/offer-properties' -or $Path -cmatch "^$candidate(/$id(/values(/$id)?)?)?$"){$read=$true}
        if($Path -cmatch '^/configuration/v2/candidate-properties/[A-Za-z0-9_-]{1,100}/values\?pageSize=100(?:&pageId=[A-Za-z0-9_.~%+-]{1,6144})?$'){$read=$true}
    }
    if($Method -ceq 'POST' -and $Path -cmatch "^$candidate/$id/values$"){$post=$true}
    if($Method -ceq 'PUT' -and $Path -cmatch "^$candidate/$id/values/$id$"){$put=$true}
    if($Method -ceq 'GET' -and $Path -ceq '/message-templates-api/v2/message-templates'){$read=$true}
    if($Method -ceq 'PUT' -and $Path -cmatch '^/message-templates-api/v2/message-templates/[A-Za-z0-9_-]{1,128}$'){$put=$true}
    if(!$read -and !$post -and !$put -and !$patch){throw 'Public API route is not allowlisted.'}
    if($patch){$ContentType='application/json-patch+json'}
    if($Path -match '/\.\.?(/|\?|$)'){throw 'Invalid API path segment.'}
    $args=@{Uri=('https://api.smartrecruiters.com'+$Path);Method=$Method;Headers=$Headers;UseBasicParsing=$true;TimeoutSec=30;MaximumRedirection=0;ErrorAction='Stop'}
    if($null -ne $Body){$args.Body=$Body;$args.ContentType=$ContentType
        if(($Path.StartsWith('/message-') -or $Path.StartsWith('/configuration/')) -and $Body -is [string]){$args.Body=[Text.Encoding]::UTF8.GetBytes($Body);$args.ContentType=if($patch){'application/json-patch+json; charset=utf-8'}else{'application/json; charset=utf-8'}}}
    try{
        [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
        $res=Invoke-WebRequest @args
        if($res.RawContentLength -gt 33554432){return @{status=0;body=@{message='Response exceeded safety limit.'}}}
        $data=$null
        if($res.Content){
            $content=[string]$res.Content
            if($content.TrimStart().StartsWith('[')){
                $envelope=ConvertFrom-Json -InputObject ('{"records":'+$content+'}') -ErrorAction Stop
                $data=$envelope.records
            }else{$data=ConvertFrom-Json -InputObject $content -ErrorAction Stop}
        }
        return @{status=[int]$res.StatusCode;body=$data}
    }catch{
        $status=0;$retry=0
        try{if($_.Exception.Response){$status=[int]$_.Exception.Response.StatusCode;$rawRetry=$_.Exception.Response.Headers['Retry-After'];if(![int]::TryParse([string]$rawRetry,[ref]$retry)){$until=[DateTimeOffset]::MinValue;if([DateTimeOffset]::TryParse([string]$rawRetry,[ref]$until)){$retry=[int][Math]::Ceiling(($until-[DateTimeOffset]::UtcNow).TotalSeconds)}}}}catch{}
        # No vendor error body, original exception or request headers may leave this function.
        return @{status=$status;body=@{message=if($status){'SmartRecruiters returned HTTP '+$status}else{'Public API network or response uncertainty.'}};retryAfter=[Math]::Max(0,$retry)}
    }
}
function Get-SRPublicHeaders($Credential,[switch]$Refresh){
    if((ConvertTo-SRUtc $Credential.expires) -le [DateTime]::UtcNow){throw 'Authentication expired. Resume and authenticate again.'}
    if($Credential.mode -eq 'key'){return @{'X-SmartToken'=$Credential.secret;Accept='application/json'}}
    if($Credential.mode -ne 'oauth'){throw 'Invalid authentication mode.'}
    if($Refresh -or !$Credential.token -or !$Credential.tokenExpiry -or (ConvertTo-SRUtc $Credential.tokenExpiry) -le [DateTime]::UtcNow.AddSeconds(30)){
        $form='grant_type=client_credentials&client_id='+[Uri]::EscapeDataString($Credential.clientId)+'&client_secret='+[Uri]::EscapeDataString($Credential.secret)
        $token=Invoke-SRPublicHttp 'POST' '/identity/oauth/token' @{Accept='application/json'} $form 'application/x-www-form-urlencoded'
        if($token.status -ne 200 -or !$token.body.access_token -or $token.body.token_type -ine 'bearer' -or [int]$token.body.expires_in -lt 1){throw 'OAuth authentication failed or token response invalid.'}
        Set-SRProperty $Credential 'token' ([string]$token.body.access_token)
        Set-SRProperty $Credential 'tokenExpiry' ([DateTime]::UtcNow.AddSeconds([Math]::Min(86400,[int]$token.body.expires_in)).ToString('o'))
    }
    return @{Authorization=('Bearer '+$Credential.token);Accept='application/json'}
}
function Invoke-SRPublicRequest($Credential,[string]$Method,[string]$Path,$Body){
    $refreshed=$false
    for($i=0;$i -lt 3;$i++){
        $headers=Get-SRPublicHeaders $Credential
        $json=if($null -ne $Body){ConvertTo-Json -InputObject $Body -Depth 100 -Compress}else{$null}
        $r=Invoke-SRPublicHttp $Method $Path $headers $json
        if($Method -ne 'GET'){return $r} # Never retry writes, even 401/429.
        if($r.status -eq 401 -and $Credential.mode -eq 'oauth' -and !$refreshed){$null=Get-SRPublicHeaders $Credential -Refresh;$refreshed=$true;continue}
        if(($r.status -eq 429 -or $r.status -ge 500) -and $i -lt 2){$wait=if($r.retryAfter){[int]$r.retryAfter}else{[Math]::Pow(2,$i)};if($wait -gt 30){return $r};Start-Sleep -Seconds $wait;continue}
        return $r
    }
    return $r
}
# Validate at the Windows boundary before journaling a write and before browser dispatch.
function Assert-SRWriteRoute($State,$Request){
    $settings=$State.settings
    if($Request.write -isnot [bool] -or !$Request.write -or $State.phase -cne 'EXECUTE' -or !$State.approvedFingerprint -or $State.reconcile -or $settings.mode -cnotin @('Create','Update')){throw 'Expected approved execution.'}
    if($Request.tenantId -cne $settings.tenantId){throw 'Write target changed.'}
    $method=if($settings.mode -ceq 'Create'){'POST'}else{'PUT'}
    $mods=$settings.modules
    if($Request.transport -ceq 'public'){
        if($Request.tag -ceq 'template-v2-save'){
            if(!$settings.publicApi -or !$settings.apiAuthorized -or !$settings.internalApproved -or $mods -cnotcontains 'communication_templates' -or $method -cne 'PUT' -or $Request.method -cne 'PUT' -or $Request.path -cnotmatch '^/message-templates-api/v2/message-templates/[A-Za-z0-9_-]{1,128}$'){throw 'Unexpected template write.'}
            return
        }
        if(!$settings.publicApi -or !$settings.apiAuthorized -or $mods -cnotcontains 'access_groups' -or $Request.tag -cne 'public-group-save' -or $Request.method -cne $method){throw 'Unexpected public write.'}
        return
    }
    if($Request.transport -cne 'browser' -or !$settings.internalApproved -or !$Request.internalApproved){throw 'Browser access was not authorized.'}
    $allowed=$false
    switch -CaseSensitive ($Request.tag) {
        'write-question-ui' {
            $module=if($Request.body.question.scope -ceq 'job_specific'){'job_specific_questions'}else{'screening_questions'}
            $allowed=($mods -ccontains $module -and $Request.method -ceq 'UI' -and $Request.body.operation -ceq $settings.mode.ToUpperInvariant() -and [bool]$Request.body.existingId -eq ($settings.mode -ceq 'Update'))
        }
        'write-question-api' {$allowed=($mods -ccontains 'screening_questions' -and $method -ceq 'POST' -and $Request.method -ceq 'POST')}
        'write-jssq' {$allowed=($mods -ccontains 'job_specific_questions' -and $method -ceq 'POST' -and $Request.method -ceq 'POST')}
        'write-set' {$allowed=($mods -ccontains 'question_sets' -and $Request.method -ceq $method)}
        'activate-set' {$allowed=($mods -ccontains 'question_sets' -and $Request.method -ceq 'PUT' -and $Request.body.active -eq $true)}
        'communication-create' {$allowed=($mods -ccontains 'communication_templates' -and $method -ceq 'POST' -and $Request.method -ceq 'POST')}
    }
    if(!$allowed){throw 'Write route differs from approved workbook operation.'}
}
function Test-SRWorkbookSelection($j){
    if($j.action -isnot [string]){return $false}
    if($j.action -cin @('cancel','connect','inventory','listValues','readSheet','previewConfig','approveConfig','reconcileConfig','closeRejected','bulkPreview','bulkApprove','bulkStatus','bulkResume','bulkStep','bulkReconcile','bulkCancel')){return $true}
    if($j.action -cne 'start' -or $j.mode -isnot [string] -or $j.mode -cnotin @('Analyze','Create','Update')){return $false}
    if($j.modules -isnot [array] -or !$j.modules.Count){return $false}
    if($j.modules.Count -gt 12 -or @($j.modules|Select-Object -Unique).Count -ne $j.modules.Count){return $false}
    if($j.resumeId -and ($j.resumeId -isnot [string] -or $j.stopped -isnot [bool] -or !$j.stopped)){return $false}
    foreach($m in $j.modules){
        if($m -isnot [string] -or $m -cnotin @('screening_questions','question_sets','job_specific_questions','communication_templates','access_groups','departments','fields','values','applications','applicationValues','offers','processes')){return $false}
    }
    return $true
}
function Get-SRConnectionHint([string]$Code){
    switch -Exact ($Code){
        'COMPANY_401' {return 'Company read returned HTTP 401. Check credential validity.'}
        'COMPANY_403' {return 'Company read returned HTTP 403. Check company read access and role.'}
        'COMPANY_429' {return 'Company read returned HTTP 429. Wait before retrying.'}
        'COMPANY_200' {return 'Company response did not include the required identity fields.'}
        'COMPANY_0' {return 'No usable company response. Check connectivity, proxy and response format.'}
        default {if($Code -cmatch '^COMPANY_([1-5][0-9]{2})$'){return ('Company read returned HTTP '+$Matches[1]+'.')};return 'Could not verify credentials or company. Check the selected credential type and connection.'}
    }
}
function Test-SRPublicConnection($Credential,[switch]$CompanyOnly){
    $c=Invoke-SRPublicRequest $Credential 'GET' '/configuration/company' $null
    if($c.status -ne 200 -or !$c.body.identifier -or !$c.body.name){throw ('COMPANY_'+[int]$c.status)}
    if($CompanyOnly){return @{id=[string]$c.body.identifier;name=[string]$c.body.name;readVerified=$false}}
    $g=Invoke-SRPublicRequest $Credential 'GET' '/configuration/access-groups?pageSize=1' $null
    if($g.status -ne 200 -or $null -eq $g.body.PSObject.Properties['content']){throw 'Access Group read permission could not be verified. Check configuration_read, Admin role and access restrictions.'}
    return @{id=[string]$c.body.identifier;name=[string]$c.body.name;readVerified=$true}
}
function Get-SRPublicCredentialPath([string]$RunDir){return Join-Path $RunDir 'api-session.dpapi'}
function Save-SRPublicCredential($Frame,$Credential){
    Add-Type -AssemblyName System.Security
    $data=[Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $Credential -Depth 6 -Compress))
    $entropy=[Text.Encoding]::UTF8.GetBytes('SR_PUBLIC_SESSION_V1|'+$Frame.runId+'|'+$Frame.settings.tenantId)
    try{
        $encrypted=[Security.Cryptography.ProtectedData]::Protect($data,$entropy,[Security.Cryptography.DataProtectionScope]::CurrentUser)
        Write-SRAtomic (Get-SRPublicCredentialPath $Frame.runDir) ([Convert]::ToBase64String($encrypted))
    }finally{[Array]::Clear($data,0,$data.Length)}
}
function Read-SRPublicCredential($Frame){
    Add-Type -AssemblyName System.Security
    $p=Get-SRPublicCredentialPath $Frame.runDir
    if(!(Test-Path -LiteralPath $p -PathType Leaf)){throw 'API session unavailable. Resume and authenticate again.'}
    $entropy=[Text.Encoding]::UTF8.GetBytes('SR_PUBLIC_SESSION_V1|'+$Frame.runId+'|'+$Frame.settings.tenantId)
    try{
        $data=[Security.Cryptography.ProtectedData]::Unprotect([Convert]::FromBase64String([IO.File]::ReadAllText($p)),$entropy,[Security.Cryptography.DataProtectionScope]::CurrentUser)
        $c=ConvertFrom-Json -InputObject ([Text.Encoding]::UTF8.GetString($data))
        if((ConvertTo-SRUtc $c.expires) -le [DateTime]::UtcNow){throw 'Expired'}
        return $c
    }catch{throw 'API session could not be decrypted or has expired. Resume and authenticate again.'}
    finally{if($data){[Array]::Clear($data,0,$data.Length)}}
}
function Remove-SRPublicCredential($Frame){if($Frame.settings.publicApi){$p=Get-SRPublicCredentialPath $Frame.runDir;Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue}}
function Invoke-SRPublicPending($Frame,$Request){
    # The checkpoint has already recorded this request and any WRITE_INTENT.
    if(!$Frame.settings.publicApi -or !$Frame.settings.apiAuthorized -or ($Frame.settings.modules -notcontains 'access_groups' -and $Frame.settings.modules -notcontains 'communication_templates') -or $Request.transport -cne 'public' -or $Request.tenantId -cne $Frame.settings.tenantId){return @{status=403;body=@{message='Public route not authorized.'}}}
    try{
        $isTemplate=$Request.path -clike '/message-templates-api/*'
        if($isTemplate -and ($Frame.settings.modules -cnotcontains 'communication_templates' -or $Frame.settings.mode -cne 'Update')){throw 'Template scope required.'}
        if(!$isTemplate -and $Request.path -cne '/configuration/company' -and $Frame.settings.modules -cnotcontains 'access_groups'){throw 'Group scope required.'}
        $credential=Read-SRPublicCredential $Frame
        if($Request.write){
            $full=Expand-SRContext $Frame
            if($full.phase -ne 'EXECUTE' -or $full.settings.mode -notin @('Create','Update') -or !$full.approvedFingerprint -or $full.approvedFingerprint -cne $full.plan.fingerprint){return @{status=403;body=@{message='Approved plan missing.'}}}
            $op=@($full.plan.ops)[$full.cursor]
            $method=if($op.operation -eq 'CREATE'){'POST'}else{'PUT'}
            $path='/configuration/access-groups'+$(if($method -eq 'PUT'){'/'+[Uri]::EscapeDataString($op.baseline.id)}else{''})
            if($isTemplate){
                Assert-SRWriteRoute $Frame $Request
                if($op.module -cne 'communication_templates' -or $op.status -cne 'READY' -or $op.operation -cne 'UPDATE' -or $op.verificationContract -cne 'PUBLIC_TEMPLATE_V2' -or $Request.path -cne ('/message-templates-api/v2/message-templates/'+$op.baseline.id) -or (ConvertTo-Json -InputObject $Request.body -Depth 100 -Compress) -cne (ConvertTo-Json -InputObject $op.publicBody -Depth 100 -Compress)){return @{status=403;body=@{message='Template differs from approved plan.'}}}
            }elseif($op.module -ne 'access_groups' -or $op.status -ne 'READY' -or $op.verificationContract -ne 'PUBLIC_INDEPENDENT_DETAIL' -or $Request.method -cne $method -or $Request.path -cne $path -or (ConvertTo-Json $Request.body -Depth 100 -Compress) -cne (ConvertTo-Json $op.expected -Depth 100 -Compress)){return @{status=403;body=@{message='Write differs from approved public plan.'}}}
            if($Frame.settings.policy.apiIdentifier){Assert-SRBrowserCompany $credential $Frame.settings.tenantId}
            $company=Invoke-SRPublicRequest $credential 'GET' '/configuration/company' $null
            if($company.status -ne 200 -or $company.body.identifier -cne (Get-SRApiIdentifier $Frame.settings)){return @{status=403;body=@{message='Authenticated company mismatch.'}}}
        }elseif($Request.method -cne 'GET'){return @{status=403;body=@{message='Read-only public route.'}}}
        $res=Invoke-SRPublicRequest $credential $Request.method $Request.path $Request.body
        Save-SRPublicCredential $Frame $credential
        return $res
    }catch{return @{status=0;body=@{message='Public API authentication or transport unavailable. Resume with fresh credentials; uncertain writes are not repeated.'}}}
}

function Get-ConfigurationInventory($Credential,$Company,$Request){
    $routes=@{departments='departments';fields='job-properties';applications='candidate-properties';offers='offer-properties';processes='hiring-processes'}
    if(!$Credential -or !$Company.id -or $Request.apiCompany -isnot [string] -or $Request.apiCompany -cne $Company.id -or $Request.kind -isnot [string] -or !$routes.ContainsKey($Request.kind)){throw 'Invalid inventory selection.'}
    $identity=Invoke-SRPublicRequest $Credential 'GET' '/configuration/company' $null
    if($identity.status -ne 200 -or $identity.body.identifier -cne $Company.id){throw 'Company changed.'}
    if($Request.kind -eq 'offers'){return @{ok=$true;items=@(Get-OfferInventory $Credential)}}
    $response=Invoke-SRPublicRequest $Credential 'GET' ('/configuration/'+$routes[$Request.kind]) $null
    $data=$response.body
    if($response.status -ne 200 -or $data.content -isnot [array] -or ($data.totalFound -isnot [int] -and $data.totalFound -isnot [long]) -or $data.totalFound -ne $data.content.Count -or $data.nextPageId){throw 'Incomplete inventory.'}
    $seen=New-Object 'Collections.Generic.HashSet[string]'
    $items=@(foreach($row in $data.content){
        $label=if($Request.kind -eq 'processes'){$row.name}else{$row.label}
        if($row.id -isnot [string] -or !$row.id.Trim() -or !$seen.Add($row.id) -or $label -isnot [string] -or !$label.Trim()){throw 'Invalid or duplicate identity.'}
        if($Request.kind -eq 'applications'){@{id=$row.id;label=$label;type=$row.type;key=$row.key}}
        else{@{id=$row.id;label=$label}}
    })
    return @{ok=$true;items=$items}
}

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
    if($Path -ceq '/configuration/offer-properties'){return Get-OfferInventory $Credential}
    $candidate=$paged -and $Path.StartsWith('/configuration/candidate-properties/')
    $size=if($candidate){100}else{200}
    if($candidate){$Path=$Path.Replace('/configuration/','/configuration/v2/')}
    $first=if($paged){$Path+'?pageSize='+$size}else{$Path}
    $url=$first
    $rows=New-Object Collections.Generic.List[object]
    for($i=0;$i -lt 100;$i++){
        $page=Get-ConfigRecord $Credential $url
        if($page.content -isnot [array]){throw 'INCOMPLETE'}
        if(!$i){$total=$page.totalFound}
        if($page.totalFound -ne $total -or ($null -ne $total -and $total -isnot [int] -and $total -isnot [long])){throw 'INCOMPLETE'}
        foreach($item in $page.content){
            if($item.id -isnot [string] -or $item.id -cnotmatch '^[a-zA-Z0-9_-]{1,100}$'){throw 'IDENTITY'}
            if(!$seen.Add($item.id)){throw 'DUPLICATE'}
            $rows.Add($item)
        }
        if(!$page.nextPageId){
            if(($null -eq $total -and !$paged) -or ($null -ne $total -and $total -ne $rows.Count)){throw 'INCOMPLETE'}
            return $rows.ToArray()
        }
        if(!$paged -or !$page.content.Count -or $page.nextPageId -isnot [string] -or $page.nextPageId.Length -gt 2048 -or !$tokens.Add($page.nextPageId)){throw 'INCOMPLETE'}
        $url=$first+'&pageId='+[Uri]::EscapeDataString($page.nextPageId)
    }
    throw 'INCOMPLETE'
}
function Get-ConfigKey([string]$Value){return ($Value.Normalize([Text.NormalizationForm]::FormKC).Trim() -replace '\s+',' ').ToLowerInvariant()}
function Resolve-ConfigItem($Items,$Ref){
    $key=Get-ConfigKey $Ref
    if(!$key){throw 'IDENTITY'}
    $found=@(foreach($row in $Items){
        if($row.id -ceq $Ref -or (([string]$row.label).Normalize([Text.NormalizationForm]::FormKC).Trim() -replace '\s+',' ').ToLowerInvariant() -ceq $key -or ($row.name -and (Get-ConfigKey $row.name) -ceq $key)){$row}
    })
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
            $name=(([string]$item.label).Normalize([Text.NormalizationForm]::FormKC).Trim() -replace '\s+',' ').ToLowerInvariant()
            if(!$index.ContainsKey($name)){$index[$name]=New-Object Collections.Generic.List[object]}
            $index[$name].Add($item)
        }
        $Snapshot[$indexKey]=$index
    }
    if($Snapshot[$indexKey].ContainsKey($key)){return $Snapshot[$indexKey][$key].ToArray()}
}
# Read exact parent detail, not merely a similarly named field from inventory.
function Get-OfferInventory($Credential){
    $data=Get-ConfigRecord $Credential '/configuration/offer-properties'
    if($data.categories -isnot [array]){throw 'INCOMPLETE'}
    $seen=New-Object 'Collections.Generic.HashSet[string]'
    foreach($category in $data.categories){
        if(!$category.id -or $category.properties -isnot [array]){throw 'INCOMPLETE'}
        foreach($property in $category.properties){
            $ref=$category.id+'/'+$property.key
            if(!$property.key -or !$property.label -or !$seen.Add($ref)){throw 'IDENTITY'}
            [ordered]@{id=$ref;label=$property.label;type=$property.type;required=$property.required}
        }
    }
}
function Get-ApplicationContract($Credential,$Parent,$Snapshot=$null){
    $base='/configuration/candidate-properties'
    $item=Resolve-ConfigItem @(Get-ConfigCachedList $Credential $base $Snapshot) $Parent
    $id=Get-ConfigId $item.id
    $key='candidate-detail:'+$id
    if($null -ne $Snapshot -and $Snapshot.ContainsKey($key)){return $Snapshot[$key]}
    $d=Get-ConfigRecord $Credential ($base+'/'+$id)
    if($d.id -cne $id -or !$d.label -or $d.label -cne $item.label -or $d.type -cne $item.type -or $d.key -cne $item.key){throw 'PARENT_DRIFT'}
    if($d.type -cnotin @('SINGLE_SELECT','MULTI_SELECT')){throw 'SELECTION_REQUIRED'}
    $contract=[ordered]@{id=$id;label=$d.label;type=$d.type;key=$d.key}
    if($null -ne $Snapshot){$Snapshot[$key]=$contract}
    return $contract
}
function Get-ConfigFieldContract($Credential,$Id,$Snapshot=$null){
    $Id=Get-ConfigId $Id
    $key='field-detail:'+ $Id
    if($null -ne $Snapshot -and $Snapshot.ContainsKey($key)){return $Snapshot[$key]}
    $d=Get-ConfigRecord $Credential ('/configuration/job-properties/'+$Id)
    if($d.id -cne $Id -or !$d.label -or $d.category -cnotin @('job','organization') -or $d.visible -isnot [bool] -or $d.active -isnot [bool] -or $d.archived){throw 'FIELD_CONFLICT'}
    $c=[ordered]@{id=$d.id;label=$d.label;category=$d.category;visible=$d.visible;active=$d.active}
    if($null -ne $Snapshot){$Snapshot[$key]=$c}
    return $c
}
function Assert-ConfigFieldContract($Credential,$Expected,$Snapshot=$null){
    $c=Get-ConfigFieldContract $Credential $Expected.id $Snapshot
    if($c.label -cne $Expected.label -or $c.category -cne $Expected.category -or $c.visible -ne $Expected.visible -or ($null -ne $Expected.active -and $c.active -ne $Expected.active)){throw 'PARENT_DRIFT'}
    return $c
}
function New-ConfigReview($Credential,$Company,$InputRow,$Snapshot=$null){
    if($null -eq $Snapshot){Assert-ConfigIdentity $Credential $Company}
    $kind=$InputRow.kind;$mode=$InputRow.mode
    if($InputRow.apiCompany -cne $Company.id -or $kind -cnotin @('departments','fields','values','processes','applications','applicationValues','offers') -or $mode -cnotin @('Analyze','Create','Update','Activate')){throw 'VALIDATION'}
    $base='/configuration/job-properties'
    $parentContract=$null
    if($kind -eq 'fields' -and $mode -eq 'Create' -and ($InputRow.category -cnotin @('job','organization') -or $InputRow.visible -isnot [bool])){throw 'VALIDATION'}
    $path=switch($kind){
        'departments' {'/configuration/departments'}
        'fields' {$base}
        'processes' {'/configuration/hiring-processes'}
        'applications' {'/configuration/candidate-properties'}
        'offers' {'/configuration/offer-properties'}
        'applicationValues' {
            $parentContract=Get-ApplicationContract $Credential $InputRow.parent $Snapshot
            if($mode -ne 'Analyze' -and $parentContract.type -cne 'SINGLE_SELECT'){throw 'SINGLE_SELECT_REQUIRED'}
            '/configuration/candidate-properties/'+$parentContract.id+'/values'
        }
        'values' {
            $parent=Resolve-ConfigItem @(Get-ConfigCachedList $Credential $base $Snapshot) $InputRow.parent
            $parentContract=Get-ConfigFieldContract $Credential $parent.id $Snapshot
            if($parentContract.label -cne $parent.label -or $parentContract.active -ne $parent.active){throw 'PARENT_DRIFT'}
            if($mode -ne 'Analyze' -and !$parentContract.active){throw 'PARENT'}
            $base+'/'+$parent.id+'/values'
        }
    }
    if($mode -ne 'Analyze' -and $kind -in @('applications','offers','processes')){throw 'UNSUPPORTED'}
    $items=@(Get-ConfigCachedList $Credential $path $Snapshot)
    $label=([string]$InputRow.label).Trim()
    $review=[ordered]@{company=$Company.id;kind=$kind;mode=$mode;path=$path;method='GET';status='READ_ONLY';body=$null;previous=$null;id=$null;label=$label;parentContract=$parentContract}
    if($mode -ne 'Create'){
        $item=Resolve-ConfigItem $items $InputRow.reference
        $review.id=$item.id
        $review.path=$path+'/'+$item.id
        if($kind -eq 'offers'){$review.path=$path}
        elseif($kind -ne 'values'){
            $listed=$item
            $item=Get-ConfigRecord $Credential $review.path
            if($item.id -cne $review.id){throw 'IDENTITY'}
            if($kind -in @('applications','applicationValues') -and $item.label -cne $listed.label){throw 'DRIFT'}
        }
        $review.previous=[ordered]@{label=$item.label;name=$item.name;active=$item.active;archived=$item.archived;category=$item.category;visible=$item.visible}
        if($kind -eq 'applications'){$review.previous['type']=$item.type;$review.previous['key']=$item.key;$review.previous['availability']=$item.availability}
        if($kind -eq 'offers'){$review.previous['type']=$item.type;$review.previous['required']=$item.required}
        if($kind -eq 'applicationValues'){$review.previous['externalCode']=$item.externalCode}
        if($kind -eq 'processes'){$review.previous['subStatuses']=$item.subStatuses}
        if($mode -eq 'Analyze'){return $review}
        if($kind -eq 'fields' -and $mode -eq 'Activate'){
            if($item.active -isnot [bool] -or $item.archived){throw 'VALIDATION'}
            if($item.active){$review.status='EXISTING';return $review}
            $review.method='PUT';$review.path+='/activation';$review.status='READY';return $review
        }
        if($mode -ne 'Update' -or $kind -notin @('fields','values','applicationValues') -or $item.archived -or !$item.label){throw 'UNSUPPORTED'}
    }
    $maxLabel=if($kind -eq 'applicationValues'){1000}else{200}
    if(!$label -or $label.Length -gt $maxLabel -or $label -match '[\x00-\x1f]'){throw 'VALIDATION'}
    $hits=@(Find-ConfigLabel $items $path $label $Snapshot)
    if($hits.Count -gt 1 -or ($hits.Count -and $mode -eq 'Update' -and $hits[0].id -cne $review.id)){throw 'DUPLICATE'}
    if($kind -eq 'processes'){throw 'UNSUPPORTED'}
    if($hits.Count){
        $hit=$hits[0]
        if($hit.archived){throw 'EXISTING_ARCHIVED'}
        if($kind -eq 'fields' -and $mode -eq 'Create'){
            $contract=Get-ConfigFieldContract $Credential $hit.id $Snapshot
            if($contract.label -cne $label -or $contract.category -cne $InputRow.category -or $contract.visible -ne $InputRow.visible){throw 'FIELD_CONFLICT'}
            $review.previous=$contract
            $review.status='EXISTING_COMPATIBLE'
        }else{$review.status='EXISTING_NAME_REVIEW'}
        $review.id=$hit.id;return $review
    }
    if($mode -eq 'Create'){
        $review.method='POST';$review.body=[ordered]@{label=$label}
        if($kind -eq 'fields'){
            if($InputRow.category -cnotin @('job','organization') -or $InputRow.visible -isnot [bool]){throw 'VALIDATION'}
            $review.body['category']=$InputRow.category;$review.body['visible']=$InputRow.visible
        }
    }elseif($kind -eq 'applicationValues'){
        $review.method='PUT';$review.body=[ordered]@{label=$label}
    }else{
        $review.method='PATCH';$review.body=@([ordered]@{op='replace';path='/label';value=$label})
    }
    $review.status='READY'
    return $review
}
function Confirm-ConfigReadback($Credential,$Company,$Review,$ReceiptId,$Snapshot=$null){
    if($null -eq $Snapshot){Assert-ConfigIdentity $Credential $Company}
    if($Review.kind -eq 'applicationValues'){
        $actual=Get-ApplicationContract $Credential $Review.parentContract.id $Snapshot
        foreach($k in 'id','label','type','key'){if($actual.$k -cne $Review.parentContract.$k){throw 'PARENT_DRIFT'}}
    }elseif($Review.parentContract){[void](Assert-ConfigFieldContract $Credential $Review.parentContract $Snapshot)}
    $path=$Review.path
    if($Review.method -ne 'POST'){$path=$path -replace '/activation$','' -replace '/[^/]+$',''}
    $list=@(Get-ConfigCachedList $Credential $path $Snapshot)
    $lookup=if($Review.mode -eq 'Activate'){$Review.id}else{$Review.label}
    $saved=Resolve-ConfigItem $list $lookup
    if(($ReceiptId -and $ReceiptId -cne $saved.id) -or ($Review.id -and $Review.id -cne $saved.id)){throw 'IDENTITY'}
    if($Review.kind -ne 'values'){
        $detail=Get-ConfigRecord $Credential ($path+'/'+$saved.id)
        if($detail.id -cne $saved.id -or $detail.label -cne $saved.label){throw 'READBACK'}
        if($Review.kind -eq 'applicationValues' -and $Review.mode -eq 'Update' -and $detail.externalCode -cne $Review.previous.externalCode){throw 'READBACK'}
        $saved=$detail
    }
    if($Review.mode -eq 'Activate'){
        if($saved.active -ne $true -or $saved.label -cne $Review.previous.label -or $saved.archived -or $saved.category -cne $Review.previous.category -or $saved.visible -ne $Review.previous.visible){throw 'READBACK'}
    }elseif($saved.label -cne $Review.label -or $saved.archived){throw 'READBACK'}
    if($Review.kind -eq 'fields' -and $Review.mode -eq 'Create' -and ($Review.body.category -cne $saved.category -or $saved.visible -isnot [bool] -or $Review.body.visible -ne $saved.visible)){throw 'READBACK'}
    if($Review.kind -eq 'fields' -and $Review.mode -eq 'Update' -and ($saved.category -cne $Review.previous.category -or $saved.visible -ne $Review.previous.visible -or $saved.active -ne $Review.previous.active)){throw 'READBACK'}
    return $saved.id
}
# Caller holds the per-company review lock. A cancelled wave cannot erase Retry-After.
function Set-ConfigCooldown($Company,[int]$Seconds){
    if($Seconds -lt 1){return}
    $path=Join-Path (Get-BulkRoot) ((Get-ConfigId $Company.id)+'.cooldown.txt')
    $until=[datetime]::UtcNow.AddSeconds($Seconds)
    if([IO.File]::Exists($path)){
        $old=ConvertTo-SRUtc ([IO.File]::ReadAllText($path))
        if($old -gt $until){$until=$old}
    }
    Write-SRAtomic $path $until.ToString('o')
    return $until.ToString('o')
}
function Assert-ConfigCooldown($Company){
    $path=Join-Path (Get-BulkRoot) ((Get-ConfigId $Company.id)+'.cooldown.txt')
    if([IO.File]::Exists($path) -and (ConvertTo-SRUtc ([IO.File]::ReadAllText($path))) -gt [datetime]::UtcNow){throw 'RATE_LIMIT'}
}
function Invoke-ConfigDecision($Credential,$Company,$Plan,[switch]$Reconcile,[string]$CloseDigest=''){
    $tenant=Get-ConfigId $Company.id
    $root=Join-Path $env:LOCALAPPDATA 'SR_Universal/ConfigReviews'
    [void][IO.Directory]::CreateDirectory($root)
    $journal=Join-Path $root ($tenant+'.json')
    $guard=[IO.File]::Open(($journal+'.lock'),'OpenOrCreate','ReadWrite','None')
    try{
        $bulk=Join-Path $root ($tenant+'.bulk.json')
        if((Test-Path -LiteralPath $bulk) -and (Read-BulkState $Company).status -notin @('COMPLETE','CANCELLED')){throw 'HOLD'}
        if($Reconcile){
            $entry=Get-Content -LiteralPath $journal -Raw -Encoding UTF8|ConvertFrom-Json
            if($entry.review.company -cne $tenant){throw 'TENANT'}
            # A failed request is closable only with a definite rejection and an unchanged baseline.
            if($entry.httpStatus -in @(400,401,403,404,405,409,422,429) -and $entry.inputRow -and !$entry.receiptId){
                if($entry.retryUtc -and (ConvertTo-SRUtc $entry.retryUtc) -gt [datetime]::UtcNow){
                    if($CloseDigest){throw 'RATE_LIMIT'}
                    return @{state='WAIT_FOR_RETRY_AFTER';http=$entry.httpStatus;retryUtc=$entry.retryUtc;review=$entry.review}
                }
                $fresh=New-ConfigReview $Credential $Company $entry.inputRow
                if($fresh.status -cne 'READY' -or (ConvertTo-Json -InputObject $fresh -Depth 15 -Compress) -cne (ConvertTo-Json -InputObject $entry.review -Depth 15 -Compress)){throw 'DRIFT'}
                $digest=(Get-FileHash -LiteralPath $journal -Algorithm SHA256).Hash
                if(!$CloseDigest){return @{state='REJECTED_UNCHANGED';http=$entry.httpStatus;at=$entry.intentUtc;review=$entry.review;digest=$digest}}
                if($CloseDigest -cne $digest){throw 'EXPIRED'}
                $id=[guid]::NewGuid().ToString('N')
                [IO.File]::Move($journal,(Join-Path $root ($id+'.rejected.json')))
                return @{state='CLOSED_NO_CHANGE';http=$entry.httpStatus;archive=$id;message='Rejection archived. No write sent. Start a fresh preview.'}
            }
            if($CloseDigest){throw 'HOLD'}
        }else{
            if($CloseDigest){throw 'HOLD'}
            if(Test-Path -LiteralPath $journal){throw 'HOLD'}
            Assert-ConfigCooldown $Company
            if(!$Plan -or $Plan.expires -lt [DateTime]::UtcNow -or $Plan.review.status -cne 'READY' -or $Plan.review.company -cne $tenant){throw 'EXPIRED'}
            $fresh=New-ConfigReview $Credential $Company $Plan.inputRow
            if((ConvertTo-Json -InputObject $fresh -Depth 15 -Compress) -cne (ConvertTo-Json -InputObject $Plan.review -Depth 15 -Compress)){throw 'DRIFT'}
            $row=[ordered]@{}
            foreach($k in @('apiCompany','kind','mode','reference','parent','label','category','visible')){$row[$k]=$Plan.inputRow.$k}
            $entry=[ordered]@{review=$fresh;inputRow=$row;intentUtc=[datetime]::UtcNow.ToString('o');receiptId=$null;state='UNCERTAIN'}
            Write-SRAtomic $journal (ConvertTo-Json -InputObject $entry -Depth 15 -Compress)
            $r=Invoke-SRPublicRequest $Credential $fresh.method $fresh.path $fresh.body
            if($r.status -notin @(200,201,204)){
                $entry.state=Get-ConfigError $r.status
                $entry['httpStatus']=[int]$r.status
                if($r.status -eq 429){$entry['retryUtc']=Set-ConfigCooldown $Company ([math]::Max(1,[int]$r.retryAfter))}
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
        $hiddenRows=0;$struckCells=0
        $rows=@(foreach($row in $book.sheets[0].rows){
            if($row.hidden){$hiddenRows++;continue}
            $values=[ordered]@{};$unsafe=@{}
            foreach($key in $row.cells.Keys){
                $cell=$row.cells[$key]
                if($cell.strike){$struckCells++;continue}
                if($null -ne $cell.formula){$unsafe[$key]='WORKBOOK_FORMULA';continue}
                if($cell.precisionRisk){$unsafe[$key]='WORKBOOK_PRECISION';continue}
                if($cell.type -eq 'e'){$unsafe[$key]='WORKBOOK_CELL_ERROR';continue}
                if(![string]::IsNullOrWhiteSpace([string]$cell.value)){$values[$key]=[string]$cell.value}
            }
            if($values.Count -or $unsafe.Count){@{row=$row.r;cells=$values;unsafe=$unsafe}}
        })
        return @{ok=$true;rows=$rows;sheet=$Request.sheet;hiddenRows=$hiddenRows;struckCells=$struckCells}
    }finally{if(Test-Path -LiteralPath $file){Remove-Item -LiteralPath $file -Force}}
}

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
        # Refuse formula/precision/error cells in recognized columns instead of silently dropping the row.
        foreach($field in $map.Keys){
            if($r.unsafe -and $r.unsafe.ContainsKey($map[$field])){$o['issue']=$r.unsafe[$map[$field]];break}
        }
        # Do not silently ignore a partial row, including invalid/missing identity.
        if($o.issue -or @($o.Values|Select-Object -Skip 2|Where-Object{([string]$_).Trim()}).Count){$o}
    })
    if(!$rows.Count -or $rows.Count -gt 1000){throw 'ROW_LIMIT'}
    return $rows
}
function Convert-BulkRow($Row,$Company){
    if($Row.issue){throw $Row.issue}
    $kind=Get-StudioKind $Row.kind;if(!$kind){throw 'UNSUPPORTED'}
    $mode=switch(Get-ConfigKey $Row.mode){'create'{'Create'} 'update'{'Update'} 'activate'{'Activate'} 'analyze'{'Analyze'} default{throw 'VALIDATION'}}
    $visible=$false
    if($kind -eq 'fields' -and $mode -eq 'Create'){
        switch(Get-ConfigKey $Row.visible){'yes'{$visible=$true} 'true'{$visible=$true} 'no'{$visible=$false} 'false'{$visible=$false} default{throw 'VISIBLE_REQUIRED'}}
    }
    if($mode -ne 'Create' -and !([string]$Row.reference).Trim()){throw 'IDENTITY'}
    $maxLabel=if($kind -eq 'applicationValues'){1000}else{200}
    if($mode -in @('Create','Update') -and (!([string]$Row.label).Trim() -or ([string]$Row.label).Trim().Length -gt $maxLabel -or [string]$Row.label -match '[\x00-\x1f]')){throw 'VALIDATION'}
    if($kind -in @('values','applicationValues') -and !([string]$Row.parent).Trim()){throw 'PARENT'}
    return [ordered]@{apiCompany=$Company.id;kind=$kind;mode=$mode;reference=([string]$Row.reference).Trim();label=([string]$Row.label).Trim();parent=([string]$Row.parent).Trim();category=(Get-ConfigKey $Row.category);visible=$visible}
}
function New-BulkStep($Id,$Row,$Request,$Phase){
    return [ordered]@{id=$Id;source=@{row=$Row.row;sheet=$Row.sheet};phase=$Phase;request=$Request;dependsOn='';parentStep='';parentContract=$null;review=$null;state='PENDING';code='';receiptId='';sentReview=$null;generated=$false;http=0}
}
function Set-BulkReview($Step,$Review){
    $Step.review=$Review
    if($Review.status -eq 'READ_ONLY'){$Step.state='READ_ONLY';$Step.receiptId=$Review.id}
    elseif($Review.status -ne 'READY'){$Step.state='SKIPPED_EXISTING';$Step.receiptId=$Review.id;$Step.code=$Review.status}
}
function New-BulkPlan($Credential,$Company,$Rows){
    Assert-ConfigIdentity $Credential $Company
    if(!$Rows -or @($Rows).Count -gt 1000){throw 'ROW_LIMIT'}
    $cache=@{};$steps=New-Object 'Collections.Generic.List[object]';$pendingFields=@{};$activations=@{};$targetKeys=@{};$generated=@{};$renames=@{}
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
            if($s.request.kind -eq 'applicationValues'){$s.request.parent=$r.parentContract.id}
            if($s.state -eq 'PENDING' -and $s.request.kind -eq 'fields' -and $s.request.mode -eq 'Create'){
                $k=Get-ConfigKey $s.request.label
                if($pendingFields.ContainsKey($k)){throw 'DUPLICATE_INPUT'};$pendingFields[$k]=$s
            }
            if($s.state -eq 'PENDING' -and $s.request.kind -eq 'fields' -and $s.request.mode -eq 'Update'){$renames[$r.id]=$s}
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
                    $a.parentContract=[ordered]@{id='';label=$parent.request.label;category=$parent.request.category;visible=$parent.request.visible;active=$null}
                    $a.parentStep=$parent.id;$a.dependsOn=$parent.id;$a.generated=$true
                    $a.review=@{status='DEFERRED';action='Activate new field if required';parent=$parent.request.label}
                    $generated[$parent.id]=$a;$steps.Add($a)
                }
                $s.parentContract=[ordered]@{id='';label=$parent.request.label;category=$parent.request.category;visible=$parent.request.visible;active=$true}
                $s.parentStep=$parent.id;$s.dependsOn=$generated[$parent.id].id
                $s.review=@{status='DEFERRED';action='Create value after verified field activation';parent=$parent.request.label;label=$s.request.label}
            }else{
                $p=Resolve-ConfigItem @(Get-ConfigCachedList $Credential '/configuration/job-properties' $cache) $s.request.parent
                $s.request.parent=$p.id
                $contract=Get-ConfigFieldContract $Credential $p.id $cache
                if($contract.label -cne $p.label -or $contract.active -ne $p.active){throw 'PARENT_DRIFT'}
                $s.parentContract=[ordered]@{id=$contract.id;label=$contract.label;category=$contract.category;visible=$contract.visible;active=$contract.active}
                if($renames.ContainsKey($p.id)){$s.parentContract.label=$renames[$p.id].request.label}
                if(!$contract.active -and $s.request.mode -ne 'Analyze'){
                    if(!$activations.ContainsKey($p.id)){throw 'PARENT'}
                    $s.dependsOn=$activations[$p.id].id;$s.parentContract.active=$true
                    # Preview against the exact existing value list now; activation is separately approved.
                    # Do not pretend an unavailable parent was active: defer only new creates.
                    if($s.request.mode -ne 'Create'){throw 'PARENT_NEW_CREATE_ONLY'}
                    $items=@(Get-ConfigCachedList $Credential ('/configuration/job-properties/'+$p.id+'/values') $cache)
                    $hits=@($items|Where-Object{(Get-ConfigKey $_.label) -eq (Get-ConfigKey $s.request.label)})
                    if($hits.Count){throw 'DUPLICATE'}
                    $s.review=@{status='DEFERRED';action='Create value after approved existing field activation';parent=$p.id;label=$s.request.label}
                }else{
                    Set-BulkReview $s (New-ConfigReview $Credential $Company $s.request $cache)
                    $s.review.parentContract=$s.parentContract
                }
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
    # Windows PowerShell 5.1 cannot guarantee a stable sort for equal phases.
    $indexed=for($i=0;$i -lt $steps.Count;$i++){
        [pscustomobject]@{order=$i;phase=$steps[$i].phase;step=$steps[$i]}
    }
    $orderedSteps=@($indexed | Sort-Object phase,order | ForEach-Object {$_.step})
    return [ordered]@{schema='API4-BULK-3';planDigest='';workbookWarnings=$null;id=[guid]::NewGuid().ToString('N');company=$Company.id;companyName=$Company.name;createdUtc=[DateTime]::UtcNow.ToString('o');status='PREVIEW';workers=1;steps=$orderedSteps;approvedUtc='';updatedUtc=''}
}
function Get-BulkRoot(){ $path=Join-Path $env:LOCALAPPDATA 'SR_Universal/ConfigReviews';[void][IO.Directory]::CreateDirectory($path);return $path }
function Get-BulkPath($Company){return Join-Path (Get-BulkRoot) ((Get-ConfigId $Company.id)+'.bulk.json')}
function Open-BulkGuard($Company){return [IO.File]::Open((Join-Path (Get-BulkRoot) ((Get-ConfigId $Company.id)+'.json.lock')),'OpenOrCreate','ReadWrite','None')}
function Get-BulkPlanDigest($Plan){
    $steps=@(foreach($s in $Plan.steps){[ordered]@{id=$s.id;source=$s.source;phase=$s.phase;request=$s.request;dependsOn=$s.dependsOn;parentStep=$s.parentStep;parentContract=$s.parentContract;review=$s.review;generated=$s.generated}})
    $immutable=[ordered]@{schema=$Plan.schema;company=$Plan.company;id=$Plan.id;workers=$Plan.workers;workbookWarnings=$Plan.workbookWarnings;steps=$steps}
    $bytes=[Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $immutable -Depth 30 -Compress))
    $sha=[Security.Cryptography.SHA256]::Create()
    try{return [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
}
function Get-BulkTextDigest([string]$Text){
    $sha=[Security.Cryptography.SHA256]::Create()
    try{return [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text))).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
}
# A single atomic head commits either an inline plan or a checked snapshot plus
# a bounded overlay. A snapshot is never changed while a head references it.
function Write-BulkChecked($Path,$Value){
    $json=ConvertTo-Json -InputObject $Value -Depth 40 -Compress
    $text=$json.Substring(0,$json.Length-1)+',"checkpointDigest":"'+(Get-BulkTextDigest $json)+'"}'
    Write-SRAtomic $Path $text
}
function Read-BulkHead($Path){
    if(![IO.File]::Exists($Path)){throw 'NOT_FOUND'}
    try{
        $raw=[IO.File]::ReadAllText($Path,[Text.Encoding]::UTF8)
        $head=ConvertFrom-Json -InputObject $raw
        if($head.schema -cin @('API4-BULK-1','API4-BULK-2') -and $head.status -notin @('COMPLETE','CANCELLED')){throw 'CHECKPOINT_VERSION'}
        if($head.schema -cne 'API4-BULK-1'){
            $m=[regex]::Match($raw,',"checkpointDigest":"([a-f0-9]{64})"}\s*$')
            if(!$m.Success -or $m.Groups[1].Value -cne (Get-BulkTextDigest ($raw.Substring(0,$m.Index)+'}'))){throw 'CHECKPOINT_DRIFT'}
        }
        if($head.schema -cnotin @('API4-BULK-1','API4-BULK-2','API4-BULK-3') -or $head.id -cnotmatch '^[a-f0-9]{32}$'){throw 'CHECKPOINT_DRIFT'}
        return $head
    }catch{if($_.Exception.Message -ceq 'CHECKPOINT_VERSION'){throw};throw 'CHECKPOINT_DRIFT'}
}
function Get-BulkSnapshotPath($Head){
    if($Head.snapshot -cnotmatch '^[a-f0-9]{32}$'){throw 'CHECKPOINT_DRIFT'}
    return Join-Path (Get-BulkRoot) ($Head.snapshot+'.snapshot.json')
}
function Save-BulkState($Company,$Plan,$Changed=$null){
    $path=Get-BulkPath $Company
    $Plan.updatedUtc=[DateTime]::UtcNow.ToString('o')
    if($Plan -is [Collections.IDictionary]){$Plan.Remove('checkpointDigest')|Out-Null}else{$Plan.PSObject.Properties.Remove('checkpointDigest')}
    $old=$null
    if($Plan.steps.Count -ge 32 -and [IO.File]::Exists($path)){
        $old=Read-BulkHead $path
        if($old.id -cne $Plan.id -or $old.company -cne $Company.id -or $old.planDigest -cne $Plan.planDigest){throw 'CHECKPOINT_DRIFT'}
    }
    if($Plan.steps.Count -lt 32 -or $Plan.status -in @('COMPLETE','CANCELLED')){
        Write-BulkChecked $path $Plan
    }else{
        $patches=@{}
        if($old -and $old.snapshot -and $Changed -and $old.owner -ceq $Plan.owner){
            foreach($patch in $old.patches){$patches[$patch.id]=$patch}
            foreach($s in $Changed){
                $patches[$s.id]=[ordered]@{id=$s.id;state=$s.state;http=$s.http;code=$s.code;receiptId=$s.receiptId;sentReview=$s.sentReview}
            }
        }
        $head=[ordered]@{schema=$Plan.schema;id=$Plan.id;owner=$Plan.owner;company=$Plan.company;updatedUtc=$Plan.updatedUtc;status=$Plan.status;planDigest=$Plan.planDigest;patches=@();snapshot='';hash=''}
        if($patches.Count -gt 0 -and $patches.Count -le 48){
            $head.patches=@($patches.Values);$head.snapshot=$old.snapshot;$head.hash=$old.hash
        }else{
            $head.snapshot=[guid]::NewGuid().ToString('N')
            $bytes=ConvertTo-Json -InputObject $Plan -Depth 35 -Compress
            $head.hash=Get-BulkTextDigest $bytes
            Write-SRAtomic (Get-BulkSnapshotPath $head) $bytes
        }
        Write-BulkChecked $path $head
    }
    # Publication succeeded. A crash before this cleanup can only leave an orphan.
    if($old.snapshot -and ($Plan.status -in @('COMPLETE','CANCELLED') -or $head.snapshot -cne $old.snapshot)){
        try{[IO.File]::Delete((Get-BulkSnapshotPath $old))}catch{}
    }
}
function Read-BulkState($Company,$RunId='',[switch]$VerifyPlan){
    $head=Read-BulkHead (Get-BulkPath $Company)
    if($head.company -cne $Company.id -or ($RunId -and $head.id -cne $RunId)){throw 'IDENTITY'}
    $plan=$head
    if($head.snapshot){
        try{
            $raw=[IO.File]::ReadAllText((Get-BulkSnapshotPath $head),[Text.Encoding]::UTF8)
            if((Get-BulkTextDigest $raw) -cne $head.hash){throw 'CHECKPOINT_DRIFT'}
            $plan=ConvertFrom-Json -InputObject $raw
            foreach($field in @('schema','id','owner','company','planDigest')){
                if($plan.$field -cne $head.$field){throw 'CHECKPOINT_DRIFT'}
            }
            if($head.patches.Count -gt 48){throw 'CHECKPOINT_DRIFT'}
            $index=@{}
            foreach($step in $plan.steps){$index[$step.id]=$step}
            foreach($patch in $head.patches){
                $step=$index[$patch.id]
                if(!$step){throw 'CHECKPOINT_DRIFT'}
                foreach($field in @('state','http','code','receiptId','sentReview')){$step.$field=$patch.$field}
            }
            $plan.status=$head.status;$plan.updatedUtc=$head.updatedUtc
        }catch{throw 'CHECKPOINT_DRIFT'}
    }
    if($plan.schema -cne 'API4-BULK-1' -and ($plan.planDigest -cnotmatch '^[a-f0-9]{64}$' -or ($VerifyPlan -and $plan.planDigest -cne (Get-BulkPlanDigest $plan)))){throw 'CHECKPOINT_DRIFT'}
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
        Assert-ConfigCooldown $Company
        Assert-BulkNoLegacyOwner $Company
        if(Test-Path -LiteralPath (Join-Path (Get-BulkRoot) ($Company.id+'.json'))){throw 'HOLD'}
        $p=Get-BulkPath $Company
        if(Test-Path -LiteralPath $p){
            $old=Read-BulkState $Company -VerifyPlan
            if($old.status -notin @('COMPLETE','CANCELLED')){throw 'HOLD'}
            [IO.File]::Move($p,(Join-Path (Get-BulkRoot) ($old.id+'.bulk.archive.json')))
        }
        $Plan['owner']=[guid]::NewGuid().ToString('N');$Plan.status='APPROVED';$Plan.workers=$Workers;$Plan.approvedUtc=[DateTime]::UtcNow.ToString('o');$Plan.planDigest=Get-BulkPlanDigest $Plan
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
    if($Step.parentContract){
        $expected=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $Step.parentContract -Depth 10 -Compress)
        if($Step.parentStep){
            $bound=@($Plan.steps|Where-Object{$_.id -ceq $Step.parentStep})
            if($bound.Count -ne 1 -or $bound[0].state -notin @('VERIFIED','RECONCILED_STATE') -or !$bound[0].receiptId){throw 'PARENT'}
            $expected.id=$bound[0].receiptId
        }
        [void](Assert-ConfigFieldContract $Credential $expected $Cache)
    }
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
        $plan=Read-BulkState $Company $RunId -VerifyPlan
        if($plan.status -notin @('COMPLETE','CANCELLED')){
            $plan | Add-Member -Force -NotePropertyName owner -NotePropertyValue ([guid]::NewGuid().ToString('N'))
            Save-BulkState $Company $plan
        }
        return $plan
    }finally{$guard.Dispose()}
}
function Invoke-BulkStep($Credential,$Company,$RunId,[switch]$Reconcile,[switch]$Cancel,[string]$Owner='',[ref]$Delta,[int]$WaveLimit=3){
    $guard=Open-BulkGuard $Company
    try{
        Assert-ConfigIdentity $Credential $Company
        $plan=Read-BulkState $Company $RunId
        if(!$Owner -or [string]$plan.owner -cne $Owner){throw 'STALE_OWNER'}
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
        Assert-ConfigCooldown $Company
        if($WaveLimit -lt 1 -or $WaveLimit -gt 3){throw 'VALIDATION'}
        $limit=[math]::Min([int]$plan.workers,$WaveLimit)
        $pending=@($plan.steps|Where-Object{$_.state -eq 'PENDING'})
        if(!$pending.Count){Set-BulkStatus $plan;Save-BulkState $Company $plan;return $plan}
        $phase=($pending|ForEach-Object {[int]$_.phase}|Measure-Object -Minimum).Minimum
        $wave=@($pending|Where-Object{$_.phase -eq $phase}|Select-Object -First $limit)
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
        if(@($wave|Where-Object{$_.state -eq 'BLOCKED'}).Count){Set-BulkStatus $plan;Save-BulkState $Company $plan $wave;return $plan}
        if($send.Count){
            # Persist every possible send before launching ANY worker.
            foreach($s in $send){$s.state='UNCERTAIN';$s.code='INTENT'}
            $plan.status='HOLD';Save-BulkState $Company $plan $wave
            $responses=@(Invoke-SRBulkTransport $Credential @($send|ForEach-Object{$_.sentReview}) $limit)
            if($responses.Count -ne $send.Count){return $plan}
            for($i=0;$i -lt $send.Count;$i++){
                $s=$send[$i];$r=$responses[$i];$s.http=[int]$r.status;$s.receiptId=[string]$r.id
                if($s.http -eq 429 -and $r.retryAfter -gt 0){
                    Set-SRProperty $s 'retryUtc' (Set-ConfigCooldown $Company $r.retryAfter)
                }
                if($s.http -in @(200,201,204)){$s.code='READBACK_PENDING'}
                elseif($s.http -in @(400,401,403,404,405,409,422,429)){$s.state='REJECTED';$s.code=Get-ConfigError $s.http}
                else{$s.code='TRANSPORT_UNCERTAIN'}
            }
            Save-BulkState $Company $plan $wave
            Assert-ConfigIdentity $Credential $Company;$cache=@{}
            foreach($s in $send){
                if($s.state -eq 'UNCERTAIN' -and $s.http -in @(200,201,204)){
                    try{$s.receiptId=Confirm-ConfigReadback $Credential $Company $s.sentReview $s.receiptId $cache;$s.state='VERIFIED';$s.code=''}
                    catch{$s.code='READBACK_UNCERTAIN'}
                }
            }
        }
        Set-BulkStatus $plan;Save-BulkState $Company $plan $wave;return $plan
    }finally{$guard.Dispose()}
}

# q10 web bootstrap. Browser sends credentials only to the local listener. The new run is created after selection.
function Get-SRPublicTargetUrl($Settings){
    if(@($Settings.modules|Where-Object{$_ -in @('screening_questions','job_specific_questions','question_sets')}).Count){return 'https://www.smartrecruiters.com/settings/screening-questions/library'}
    if($Settings.modules -contains 'communication_templates'){return 'https://www.smartrecruiters.com/settings/templates/communication-templates'}
    if($Settings.modules -contains 'application_fields'){return 'https://www.smartrecruiters.com/settings/configuration/application-fields'}
    if($Settings.modules -contains 'access_groups'){return 'https://www.smartrecruiters.com/settings/permissions/access-groups'}
    return 'https://www.smartrecruiters.com/settings/'
}
# The company identifier can be a careers-site slug. An unrelated browser ID
# must never be accepted based on a user-supplied mapping or name similarity.
function Get-SRApiIdentifier($Settings){
 if($Settings.policy.apiIdentifier){return $Settings.policy.apiIdentifier}
 return $Settings.tenantId
}
function Assert-SRBrowserCompany($Credential,$Tenant){
 if(!$Credential -or $Tenant -isnot [string] -or $Tenant -cnotmatch '^[0-9a-f]{24}$'){throw 'MIXED_ID_FORMAT'}
 try{$proof=Invoke-SRPublicRequest $Credential 'GET' '/configuration/job-ad-fields' $null}catch{throw 'MIXED_ID_UNAVAILABLE'}
 if($proof.status -ne 200){throw ('MIXED_ID_HTTP_'+[int]$proof.status)}
 if($proof.body.companyId -isnot [string] -or $proof.body.companyId -cnotmatch '^[0-9a-f]{24}$'){throw 'MIXED_ID_UNAVAILABLE'}
 if($proof.body.companyId -cne $Tenant){throw 'MIXED_ID_MISMATCH'}
}
function Get-SRStartError([string]$Reason,[string]$Stage){
 switch -Regex ($Reason){
  '^MIXED_ID_MISMATCH$' {return 'The authenticated API company belongs to another browser tenant. Check the signed-in Settings tab and reconnect with the matching credential. No write started.'}
  '^MIXED_ID_FORMAT$' {return 'For a combined run enter the exact ID from the Settings banner, including all 24 lowercase hexadecimal characters when the API uses a different identifier. A name alone cannot establish a match.'}
  '^MIXED_ID_HTTP_([0-9]{1,3})$' {return ('Company ID verification returned HTTP '+$Matches[1]+'. The read-only job-ad-fields check may be unavailable for this company or credential. Run the API and browser modules separately until the match can be verified.')}
  '^MIXED_ID_UNAVAILABLE$' {return 'The API did not supply a verifiable browser company ID. Run API and browser modules separately or check access to the job-ad-fields read endpoint.'}
  '^MIXED_ID_CREDENTIAL$' {return 'Reconnect to the API and confirm its authenticated company before preview.'}
 }
 switch($Stage){
  'selection' {return 'Check the browser tenant ID and both authorization boxes. Select only question modules when using the question-only worksheet option.'}
  'resume' {return 'Check the previous run version, target, modules and saved checkpoint. Resume only with the same version after the earlier run stops.'}
  'workbook' {return 'Select a saved .xlsx or .xlsm workbook under 25 MiB with a valid file name.'}
  'stage' {return 'Could not stage the workbook or protected session. Check local folder permissions, free space and Windows credential protection.'}
  default {return 'Request could not be prepared. Check workbook, target, module selection and previous run status. No new vendor write was initiated.'}
 }
}
function Convert-SRHybridSettings($j,$Company,$Credential=$null){
    if($j.modules -isnot [Array] -or $j.mode -isnot [string] -or @($j.modules|Where-Object{$_ -isnot [string]}).Count){throw 'Invalid module selection.'}
    $extra=@($j.modules|Where-Object{$_ -cin @('departments','fields','values','applications','applicationValues','offers','processes')})
    $core=@($j.modules|Where-Object{$_ -cnotin $extra})
    $api=($extra.Count -gt 0 -or $j.modules -contains 'access_groups' -or ($j.mode -ceq 'Update' -and $j.modules -contains 'communication_templates'))
    $browser=@($core|Where-Object{$_ -ne 'access_groups'}).Count -gt 0
    $tenant='';$label=''
    if($browser){
        if($j.browserConfirm -isnot [bool] -or !$j.browserConfirm){throw 'Confirm the authorized browser target.'}
        $value=([string]$j.tenant).Normalize([Text.NormalizationForm]::FormKC).Trim() -replace '\s+',' '
        if($value.Length -le 350 -and $value -cmatch '\(([A-Za-z0-9_-]{3,100})\)$'){$tenant=$Matches[1];$label=$value}
        elseif($value -cmatch '^[A-Za-z0-9_-]{3,100}$'){$tenant=$value}
        elseif($value.Length -le 180 -and $value -match '(?i)\b(dev|test|demo|sandbox)\b'){$label=$value}
        else{throw 'Enter an exact browser tenant ID or visible DEV/test banner.'}
    }
    $mapped=$false
    if($api){
        if(!$Company -or $j.apiConfirm -isnot [bool] -or !$j.apiConfirm -or $j.apiCompany -isnot [string] -or $j.apiCompany -cne $Company.id){throw 'MIXED_ID_CREDENTIAL'}
        if($browser -and $tenant -cne $Company.id){
            Assert-SRBrowserCompany $Credential $tenant
            $mapped=$true
        }else{$tenant=$Company.id}
    }
    # Preserve legacy target and authorization contract for browser modules. API-only must not require browser approval.
    $settings=New-SRRunSettings $j.modules $j.mode $tenant $label $true ($browser -or $api) 'AUTO' $false 0
    foreach($field in 'qDiversity','qComma','qFast'){
        if($null -ne $j.$field -and $j.$field -isnot [bool]){throw 'Question defaults must use checkboxes.'}
    }
    if($null -ne $j.qSize -and ($j.qSize -isnot [string] -or $j.qSize -cnotin @('','Small','Large'))){throw 'Use Small, Large or no size default.'}
    if($j.qFast -and @($j.modules|Where-Object {$_ -notin @('screening_questions','job_specific_questions','question_sets')}).Count){throw 'Select only question modules for question tabs only.'}
    $settings.policy.freeTextSize=if($null -eq $j.qSize){'Small'}else{[string]$j.qSize}
    $settings.policy.diversityBlankNo=($null -eq $j.qDiversity -or $j.qDiversity -eq $true)
    $settings.policy.commaOptions=[bool]$j.qComma
    $settings.policy.questionTabsOnly=[bool]$j.qFast
    $settings.modules=$core
    $settings.policy.groupLookups=$true
    if($mapped){$settings.policy.apiIdentifier=$Company.id}
    if($extra.Count){$settings.policy.studio=$extra}
    $settings.internalApproved=$browser
    $settings.requireCompleteSets=$true
    $settings.localPreflight=$true
    if($api){$settings.publicApi=$true;$settings.apiAuthorized=$true;if(!$browser){$settings.target=@{kind='PUBLIC_API_COMPANY';label=($Company.name+' ('+$Company.id+')');confirmed=$true}}}
    return $settings
}
function Complete-SRWorkbookPreflight($Frame){
    if(!$Frame.deferredWorkbook){return}
    if($Frame.phase -cne 'DISCOVER' -or $Frame.cursor -ne 0 -or $Frame.approvedFingerprint -or $Frame.trace.Count){throw 'Unexpected pending workbook.'}
    $pending=$Frame.deferredWorkbook
    if($pending.name -notmatch '^input-[^\\/:*?"<>|]+\.(xlsx|xlsm)$'){throw 'Invalid workbook path.'}
    $path=Join-Path $Frame.runDir $pending.name
    if((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -cne $pending.sha){throw 'Workbook changed before import.'}
    if(!$Frame.settings.modules.Count -and $Frame.settings.policy.studio){
        $book=@{sheets=@();path=$path;fingerprint=$pending.sha;parseMilliseconds=0}
    }else{
        $book=Read-SRWorkbook $path -SkipDocuments -SelectedModules $Frame.settings.modules -QuestionSheetsOnly:([bool]$Frame.settings.policy.questionTabsOnly)
    }
    if($book.fingerprint -ine $pending.sha){throw 'Workbook changed during import.'}
    $Frame.PSObject.Properties.Remove('deferredWorkbook')
    $Frame.PSObject.Properties.Remove('bridge')
    Set-SRProperty $Frame 'workbook' $book
    Save-SRContext $Frame
    Save-SRCheckpoint $Frame
    Add-SRJournal $Frame.runDir @{at=[DateTime]::UtcNow.ToString('o');event='WORKBOOK_READ';workbookMs=$book.parseMilliseconds;worksheetCount=@($book.sheets).Count}
}
function Test-SRRunConnection($Selection,$Credential,$Company){
    if(!$Selection.publicApi){return}
    Assert-ConfigIdentity $Credential $Company
    $paths=@()
    if($Selection.modules -contains 'access_groups'){$paths+='/configuration/access-groups?pageSize=1'}
    if($Selection.mode -eq 'Update' -and $Selection.modules -contains 'communication_templates'){$paths+='/message-templates-api/v2/message-templates'}
    foreach($path in $paths){
        $probe=Invoke-SRPublicRequest $Credential 'GET' $path $null
        if($probe.status -ne 200){throw ('Module read returned HTTP '+[int]$probe.status+'. Check API permissions, connection and company.')}
        if($path.StartsWith('/message-') -and $probe.body -isnot [array]){throw 'Message Templates V2 response was incomplete.'}
        if($path.StartsWith('/configuration/') -and $probe.body.content -isnot [array]){throw 'Access Groups response was incomplete.'}
    }
}
function Invoke-SRHybridBootstrap([string]$SelectorPath){
    $listener=$null;$cred=$null;$company=$null;$closure=$null;$pendingReview=$null;$pendingBulk=$null;$bulkRun=$null;$bulkOwner=''
    try{
        $csrf=[Guid]::NewGuid().ToString('N')+[Guid]::NewGuid().ToString('N')
        $html=[IO.File]::ReadAllText($SelectorPath).Replace('__SR_CSRF__',$csrf)
        $listener=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0);$listener.Start(8)
        $authority='127.0.0.1:'+([Net.IPEndPoint]$listener.LocalEndpoint).Port;$route='/run/'+[Guid]::NewGuid().ToString('N')
        # Avoid resolving chrome.exe to a separate Chromium installation.
        $chrome='chrome.exe'
        foreach($base in @($env:ProgramFiles,${env:ProgramFiles(x86)},$env:LOCALAPPDATA)){
            if(!$base){continue}
            $candidatePath=Join-Path $base 'Google\Chrome\Application\chrome.exe'
            if(Test-Path -LiteralPath $candidatePath -PathType Leaf){$chrome=$candidatePath;break}
        }
        try{Start-Process -FilePath $chrome -ArgumentList @('--new-tab',('http://'+$authority+$route)) -ErrorAction Stop}
        catch{throw 'CHROME_START_FAILED. Check Chrome installation and the Power Automate extension in your signed-in profile.'}
        $deadline=[DateTime]::UtcNow.AddMinutes(20)
        while([DateTime]::UtcNow -lt $deadline){
            if(!$listener.Pending()){Start-Sleep -Milliseconds 80;continue}
            $client=$listener.AcceptTcpClient();$stream=$null;$newRun=$null;$stage='request'
            try{
                $client.ReceiveTimeout=5000;$client.SendTimeout=5000;$stream=$client.GetStream()
                $req=Read-SRDirectRequest $stream $authority $route 36700160
                if($req.status -ne 200){Send-SRDirectResponse $stream $req.status 'application/json' '{"ok":false,"message":"Invalid local request."}';continue}
                if($req.method -eq 'GET'){Send-SRDirectResponse $stream 200 'text/html' $html;continue}
                $j=ConvertFrom-Json -InputObject $req.body -ErrorAction Stop
                if($j.csrf -cne $csrf){Send-SRDirectResponse $stream 403 'application/json' '{"ok":false,"message":"Session authorization failed."}';continue}
                if(!(Test-SRWorkbookSelection $j)){
                    Send-SRDirectResponse $stream 400 'application/json' '{"ok":false,"message":"Check the workbook operation and modules."}'
                    continue
                }
                if($j.action -ceq 'cancel'){Send-SRDirectResponse $stream 200 'application/json' '{"ok":true}';return @{status='CANCELLED'}}
                if($j.action -ceq 'connect'){
                    $cred=$null;$company=$null;$closure=$null;$pendingReview=$null;$pendingBulk=$null;$bulkRun=$null;$bulkOwner=''
                    try{$candidate=New-SRPublicCredential $j;$target=Test-SRPublicConnection $candidate -CompanyOnly;$cred=$candidate;$company=$target
                        Send-SRDirectResponse $stream 200 'application/json' (ConvertTo-Json -InputObject @{ok=$true;company=$target} -Compress)
                    }catch{
                        $hint=Get-SRConnectionHint $_.Exception.Message
                        Send-SRDirectResponse $stream 400 'application/json' (ConvertTo-Json -InputObject @{ok=$false;message=$hint} -Compress)
                    }
                    continue
                }
                if($j.action -cin @('previewConfig','approveConfig','reconcileConfig','closeRejected','listValues')){
                    try{
                        if(!$company.id -or $j.apiCompany -cne $company.id){throw 'TENANT'}
                        $result=@{ok=$true}
                        if($j.action -ceq 'listValues'){
                            Assert-ConfigIdentity $cred $company
                            if($j.kind -ceq 'applicationValues'){
                                $base='/configuration/candidate-properties'
                                $parent=Get-ApplicationContract $cred $j.parent
                            }else{
                                $base='/configuration/job-properties'
                                $parent=Resolve-ConfigItem @(Get-ConfigList $cred $base) $j.parent
                            }
                            $result.items=@(Get-ConfigList $cred ($base+'/'+$parent.id+'/values')|ForEach-Object{@{id=$_.id;label=$_.label}})
                        }elseif($j.action -ceq 'previewConfig'){
                            $pendingReview=$null
                            $result.review=New-ConfigReview $cred $company $j
                            if($result.review.status -ceq 'READY'){
                                $result.ticket=[guid]::NewGuid().ToString('N')
                                $pendingReview=@{ticket=$result.ticket;review=$result.review;inputRow=$j;expires=[DateTime]::UtcNow.AddMinutes(10)}
                            }
                        }elseif($j.action -ceq 'approveConfig'){
                            $pending=$pendingReview;$pendingReview=$null
                            if(!$pending -or $j.ticket -isnot [string] -or $pending.ticket -cne $j.ticket -or $j.confirm -isnot [string] -or $j.confirm -cne $company.id -or $j.mode -cne $pending.review.mode){throw 'EXPIRED'}
                            $result.review=Invoke-ConfigDecision $cred $company $pending
                        }elseif($j.action -ceq 'closeRejected'){
                            $reviewed=$closure;$closure=$null;$pendingReview=$null
                            if(!$reviewed -or $reviewed.expires -lt [datetime]::UtcNow -or $j.closure -isnot [string] -or $j.closure -cne $reviewed.token -or $j.confirm -isnot [string] -or $j.confirm -cne $company.id -or $reviewed.company -cne $company.id){throw 'EXPIRED'}
                            $result.review=Invoke-ConfigDecision $cred $company $null -Reconcile -CloseDigest $reviewed.digest
                        }else{
                            $pendingReview=$null;$closure=$null
                            $result.review=Invoke-ConfigDecision $cred $company $null -Reconcile
                            if($result.review.state -ceq 'REJECTED_UNCHANGED'){
                                $result.closure=[guid]::NewGuid().ToString('N')
                                $closure=@{token=$result.closure;digest=$result.review.digest;company=$company.id;expires=[datetime]::UtcNow.AddMinutes(5)}
                                $result.review.Remove('digest')
                            }
                        }
                        Send-SRDirectResponse $stream 200 'application/json' (ConvertTo-Json -InputObject $result -Depth 20 -Compress)
                    }catch{
                        $msg=$_.Exception.Message
                        if($msg -cnotmatch '^(HOLD(_[A-Z_]+)?|AUTHENTICATION|PERMISSION|TENANT|RATE_LIMIT|SERVER|TRANSPORT|UNSUPPORTED|VALIDATION|IDENTITY|INCOMPLETE|DUPLICATE|PARENT|PARENT_DRIFT|FIELD_CONFLICT|EXISTING_ARCHIVED|DRIFT|EXPIRED|NOT_FOUND)$'){$msg='UNAVAILABLE'}
                        Send-SRDirectResponse $stream 400 'application/json' (ConvertTo-Json -InputObject @{ok=$false;message=($msg+'. Check the selection and reconcile possible sends before retrying.')} -Compress)
                    }
                    continue
                }
                if($j.action -cin @('bulkPreview','bulkApprove','bulkStatus','bulkResume','bulkStep','bulkReconcile','bulkCancel')){
                    try{
                        if(!$cred -or !$company.id -or $j.apiCompany -cne $company.id){throw 'TENANT'}
                        $result=@{ok=$true}
                        if($j.action -eq 'bulkPreview'){
                            $pendingBulk=$null
                            if(($j.headerRow -isnot [int] -and $j.headerRow -isnot [long]) -or $j.headerRow -lt 1 -or $j.headerRow -gt 1000 -or ($j.workers -isnot [int] -and $j.workers -isnot [long]) -or $j.workers -lt 1 -or $j.workers -gt 3 -or $j.execute -isnot [bool]){throw 'VALIDATION'}
                            $sheet=Read-ConfigSheet $j
                            $rows=@(Get-BulkWorkbookRows $sheet $j.headerRow)
                            $plan=New-BulkPlan $cred $company $rows
                            $plan.workers=$j.workers
                            $plan.workbookWarnings=[ordered]@{hiddenRows=$sheet.hiddenRows;struckCells=$sheet.struckCells}
                            $result.plan=$plan
                            if($j.execute -and !@($plan.steps|Where-Object{$_.state -eq 'INVALID'}).Count -and @($plan.steps|Where-Object{$_.state -eq 'PENDING'}).Count){
                                $result.ticket=[guid]::NewGuid().ToString('N')
                                $pendingBulk=@{ticket=$result.ticket;plan=$plan;workers=$j.workers;expires=[DateTime]::UtcNow.AddMinutes(10)}
                            }
                        }elseif($j.action -eq 'bulkStatus'){
                            Assert-ConfigIdentity $cred $company
                            $result.plan=Read-BulkState $company
                        }else{
                            if($j.confirm -isnot [string] -or $j.confirm -cne $company.id){throw 'TENANT'}
                            if($j.action -eq 'bulkApprove'){
                                $p=$pendingBulk;$pendingBulk=$null
                                if(!$p -or $p.expires -lt [DateTime]::UtcNow -or $j.ticket -isnot [string] -or $j.ticket -cne $p.ticket){throw 'EXPIRED'}
                                $result.plan=Start-BulkRun $cred $company $p.plan $p.workers
                                $bulkRun=$result.plan.id;$bulkOwner=$result.plan.owner
                            }elseif($j.action -eq 'bulkResume'){
                                if($j.stopped -isnot [bool] -or !$j.stopped -or $j.runId -isnot [string] -or $j.runId -cnotmatch '^[a-f0-9]{32}$'){throw 'VALIDATION'}
                                $result.plan=Resume-BulkOwner $cred $company $j.runId
                                $bulkRun=$result.plan.id;$bulkOwner=$result.plan.owner
                            }else{
                                if(!$bulkRun -or $j.runId -cne $bulkRun){throw 'EXPIRED'}
                                $limit=3
                                if($j.action -ceq 'bulkStep' -and $null -ne $j.waveLimit){
                                    if(($j.waveLimit -isnot [int] -and $j.waveLimit -isnot [long]) -or $j.waveLimit -lt 1 -or $j.waveLimit -gt 3){throw 'VALIDATION'}
                                    $limit=[int]$j.waveLimit
                                }
                                $delta=$null
                                $result.plan=Invoke-BulkStep $cred $company $bulkRun -Owner $bulkOwner -WaveLimit $limit -Delta ([ref]$delta) -Reconcile:($j.action -eq 'bulkReconcile') -Cancel:($j.action -eq 'bulkCancel')
                            }
                        }
                        if($j.action -eq 'bulkStep' -and $j.compact -eq $true -and $delta -and $result.plan.status -eq 'APPROVED'){
                            $result.delta=@{id=$result.plan.id;updatedUtc=$result.plan.updatedUtc;steps=@($delta)}
                            $result.Remove('plan')
                        }
                        $deadline=[DateTime]::UtcNow.AddMinutes(20)
                        Send-SRDirectResponse $stream 200 'application/json' (ConvertTo-Json -InputObject $result -Depth 30 -Compress)
                    }catch{
                        $msg=Get-BulkCode $_
                        Send-SRDirectResponse $stream 400 'application/json' (ConvertTo-Json -InputObject @{ok=$false;message=($msg+'. Check the batch or load its checkpoint. Never replay uncertain writes.')} -Compress)
                    }
                    continue
                }
                if($j.action -ceq 'readSheet'){
                    $pendingReview=$null
                    $sheetResult=Read-ConfigSheet $j
                    Send-SRDirectResponse $stream 200 'application/json' (ConvertTo-Json -InputObject $sheetResult -Depth 8 -Compress)
                    continue
                }
                if($j.action -ceq 'inventory'){
                    try{
                        $snapshot=Get-ConfigurationInventory $cred $company $j
                        Send-SRDirectResponse $stream 200 'application/json' (ConvertTo-Json -InputObject $snapshot -Depth 5 -Compress)
                    }catch{Send-SRDirectResponse $stream 400 'application/json' '{"ok":false,"message":"Inventory unavailable. Check the company, read permissions and response completeness."}'}
                    continue
                }
                if($j.action -cne 'start'){throw 'Invalid local action.'}
                $stage=if($j.resumeId){'resume'}else{'selection'}
                $root=Join-Path $env:LOCALAPPDATA 'SR_Universal\Runs';[void][IO.Directory]::CreateDirectory($root)
                if($j.resumeId){
                    if($j.resumeId -cnotmatch '^\d{8}_\d{6}_[a-f0-9]{8}$' -or $j.stopped -isnot [bool] -or !$j.stopped){throw 'Enter a valid run ID and confirm previous PAD execution stopped.'}
                    $runDir=Join-Path $root $j.resumeId
                    $p=Join-Path $runDir 'checkpoint.json';$frame=Read-SRHead $p
                    if($frame.runId -cne $j.resumeId -or $frame.version -ne '1.5.1-dev8.2' -or $frame.phase -eq 'COMPLETE' -or (Test-Path -LiteralPath (Join-Path $runDir 'retired.flag'))){throw 'This checkpoint cannot be resumed.'}
                    if([IO.Path]::GetFullPath([string]$frame.runDir) -ine [IO.Path]::GetFullPath($runDir)){throw 'Run path differs.'}
                    $selected=Convert-SRHybridSettings $j $company $cred
                    Test-SRRunConnection $selected $cred $company
                    if(($selected.policy.studio -join ',') -cne ($frame.settings.policy.studio -join ',')){throw 'API module selection changed.'}
                    if($frame.settings.policy.studio -and $frame.phase -ne 'EXECUTE' -and (Test-Path -LiteralPath (Join-Path $runDir 'studio-run.txt'))){throw 'Inspect the API bulk checkpoint first. Begin a fresh plan after reconciliation.'}
                    if($selected.policy.apiIdentifier -cne $frame.settings.policy.apiIdentifier -or $selected.mode -cne $frame.settings.mode -or $selected.tenantId -cne $frame.settings.tenantId -or $selected.target.label -cne $frame.settings.target.label -or (($selected.modules|Sort-Object) -join ',') -cne (($frame.settings.modules|Sort-Object) -join ',')){throw 'Resume requires identical operation, modules and target.'}
                    if($frame.phase -eq 'EXECUTE'){
                        $resumeContext=Expand-SRContext $frame
                        if($selected.mode -ceq 'Analyze' -or !$frame.approvedFingerprint -or $resumeContext.plan.fingerprint -cne $frame.approvedFingerprint){throw 'Approved checkpoint required.'}
                    }
                    if($frame.settings.publicApi){if(!$cred -or !$company -or $company.id -cne (Get-SRApiIdentifier $frame.settings) -or !$j.apiConfirm){throw 'Resume requires fresh credentials for the same authenticated company.'}}
                    Set-SRProperty $frame 'workerId' ([Guid]::NewGuid().ToString('N'))
                    if($frame.phase -eq 'EXECUTE'){Set-SRProperty $frame 'resumeConfirmedStop' $true;Enter-SRTenantLock $frame}
                    Reset-SRResumeTrace $frame
                    if($frame.settings.publicApi){Save-SRPublicCredential $frame $cred}
                    Save-SRCheckpoint $frame
                    Add-SRJournal $runDir @{at=[DateTime]::UtcNow.ToString('o');event='RESUME';cursor=$frame.cursor;reconcile=$frame.reconcile}
                }else{
                    $settings=Convert-SRHybridSettings $j $company $cred
                    try{Test-SRRunConnection $settings $cred $company}catch{
                        $reason=$_.Exception.Message
                        if($reason -notmatch '^(Module read returned HTTP [0-9]+\.|Message Templates V2 response|Access Groups response)'){$reason='Could not verify the API company. Reconnect and confirm the selected company.'}
                        Send-SRDirectResponse $stream 400 'application/json' (ConvertTo-Json -InputObject @{ok=$false;message=$reason} -Compress)
                        continue
                    }
                    $stage='workbook'
                    if($j.fileName -isnot [string] -or $j.fileName -notmatch '^[^\\/:*?"<>|\x00-\x1f]{1,200}\.(xlsx|xlsm)$' -or $j.workbook -isnot [string] -or $j.workbook.Length -gt 34952536){throw 'Select a valid XLSX/XLSM workbook under 25 MiB.'}
                    $bytes=[Convert]::FromBase64String($j.workbook)
                    if($bytes.Length -lt 4 -or $bytes.Length -gt 26214400 -or $bytes[0] -ne 80 -or $bytes[1] -ne 75){throw 'Workbook format or file size is invalid.'}
                    $stage='stage'
                    $runId=[DateTime]::Now.ToString('yyyyMMdd_HHmmss')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
                    $runDir=Join-Path $root $runId;[void][IO.Directory]::CreateDirectory($runDir);$newRun=$runDir
                    $inputPath=Join-Path $runDir ('input-'+$j.fileName);[IO.File]::WriteAllBytes($inputPath,$bytes)
                    # Only stage the bytes. PAD verifies the Chrome connection before XML parsing.
                    $pendingInput=@{name=('input-'+$j.fileName);sha=(Get-FileHash -LiteralPath $inputPath -Algorithm SHA256).Hash}
                    if($settings.policy.studio){$settings.policy.studioHash=$pendingInput.sha}
                    $frame=@{version='1.5.1-dev8.2';runId=$runId;runDir=$runDir;phase='DISCOVER';settings=$settings;deferredWorkbook=$pendingInput;trace=@();cursor=0;reconcile=$false;approvedFingerprint='';startedAt=[DateTime]::UtcNow.ToString('o')}
                    if($settings.publicApi){Save-SRPublicCredential $frame $cred}
                    Save-SRCheckpoint $frame
                    Add-SRJournal $runDir @{at=[DateTime]::UtcNow.ToString('o');event='RUN_STARTED';workbookHash=$pendingInput.sha;settings=$settings}
                    Write-SRAtomic (Join-Path $runDir 'progress.json') '{"stage":"ATTACH_CHROME","detail":"Waiting for PAD. Check the Power Automate extension and browser profile if attachment fails. Workbook parsing has not started."}'
                    $newRun=$null
                }
                Initialize-SRMonitor $frame
                Start-Process -FilePath (Join-Path $frame.runDir 'run.html')|Out-Null
                Send-SRDirectResponse $stream 200 'application/json' '{"ok":true}'
                return @{status='READY';runDir=$frame.runDir;apiOnly=($frame.settings.publicApi -eq $true -and !$frame.settings.internalApproved);plannerUrl=('http://'+$authority+$route);targetUrl=(Get-SRPublicTargetUrl $frame.settings);frameB64=(ConvertTo-SRB64 (Get-SRCompact $frame))}
            }catch{
                if($newRun){Remove-Item -LiteralPath $newRun -Recurse -Force -ErrorAction SilentlyContinue}
                $safeError=Get-SRStartError $_.Exception.Message $stage
                if($stream){try{Send-SRDirectResponse $stream 400 'application/json' (ConvertTo-Json -InputObject @{ok=$false;message=$safeError} -Compress)}catch{}}
            }finally{if($stream){$stream.Dispose()};$client.Close()}
        }
        return @{status='CANCELLED';message='Local selection expired.'}
    }finally{if($listener){$listener.Stop()};$cred=$null;$company=$null}
}

function Get-StudioKind($Name){
    switch((Get-ConfigKey $Name) -replace '[ _-]',''){
        {$_ -in @('department','departments')} {'departments'}
        {$_ -in @('jobfield','jobfields','fields','field')} {'fields'}
        {$_ -in @('applicationfield','applicationfields','candidateproperties','applications')} {'applications'}
        {$_ -in @('applicationfieldvalue','applicationfieldvalues','candidatepropertyvalues','applicationvalues')} {'applicationValues'}
        {$_ -in @('offerproperty','offerproperties','offers')} {'offers'}
        {$_ -in @('jobfieldvalue','jobfieldvalues','values','value')} {'values'}
        {$_ -in @('hiringprocess','hiringprocesses','processes')} {'processes'}
        default {return $null}
    }
}

# DEV8. All API proposals are built locally from the uploaded file, never from browser payloads.
function New-StudioRow($key,$module,$name,$op,$row,$status,$code,$message,$detail){
    $source=[pscustomobject]@{sheet='API Bulk';row=$row}
    return [pscustomobject]@{key=('studio-'+$key);module=$module;name=$name;operation=$op;source=$source;object=@{source=$source;data=$detail.input};expected=$detail.review;status=$status;code=$code;message=$message;report=$detail}
}
function New-StudioPreview($Frame){
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $chosen=@($Frame.settings.policy.studio)
    $mode=$Frame.settings.mode
    $cred=Read-SRPublicCredential $Frame
    $company=Test-SRPublicConnection $cred -CompanyOnly
    if(!$Frame.settings.apiAuthorized -or (Get-SRApiIdentifier $Frame.settings) -cne $company.id){throw 'API identity changed before preview.'}
    $inputFiles=@(Get-ChildItem -LiteralPath $Frame.runDir -Filter 'input-*' -File)
    if($inputFiles.Count -ne 1){throw 'Expected one staged workbook.'}
    $source=$inputFiles[0].FullName
    $hash=(Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
    if($hash -ine $Frame.settings.policy.studioHash -or $hash -ine $Frame.plan.workbookFingerprint){throw 'The staged workbook changed. Start a fresh run.'}
    $book=Read-SRWorkbook $source -SkipDocuments -ExactSheet 'API Bulk'
    if($book.fingerprint -ine $hash){throw 'Workbook changed during API validation.'}
    $issue='NO_API_ROWS';$rows=@()
    if($book.sheets.Count){
      try{
        if($book.sheets.Count -ne 1 -or $book.sheets[0].state -ne 'visible' -or $book.sheets[0].merges.Count){throw 'HEADER'}
        $data=@(foreach($r in $book.sheets[0].rows){
          $cells=@{};$unsafe=@{}
          foreach($col in $r.cells.Keys){
            $c=$r.cells[$col];if($c.strike -or $r.hidden -or $null -ne $c.formula -or $c.precisionRisk -or $c.type -eq 'e' -or $c.dateValue){$unsafe[$col]='UNSAFE_CELL'}
            if(([string]$c.value).Trim()){$cells[$col]=[string]$c.value}
          }
          if($r.r -eq 1 -and $unsafe.Count){throw 'HEADER'}
          if($cells.Count -or $unsafe.Count){@{row=$r.r;cells=$cells;unsafe=$unsafe}}
        })
        $rows=@(Get-BulkWorkbookRows @{sheet='API Bulk';rows=$data} 1)
      }catch{$issue='CHECK_API_SHEET';$rows=@()}
    }
    $ops=New-Object 'Collections.Generic.List[object]'
    $selected=New-Object 'Collections.Generic.List[object]'
    $rowMap=@{};$touched=@{};$unknown=$false
    foreach($row in $rows){
      $kind=Get-StudioKind $row.kind
      if(!$kind){
        $unknown=$true
        $ops.Add((New-StudioRow ('unknown'+$row.row) 'API Bulk' 'Unknown module' 'REVIEW' $row.row 'REVIEW_REQUIRED' 'UNKNOWN_API_MODULE' 'Correct the Module cell before including this row.' @{}))
        continue
      }
      if($chosen -cnotcontains $kind){continue}
      $touched[$kind]=$true
      $action=([string]$row.mode).Trim()
      $reason=''
      if($row.issue){$reason='UNSAFE_CELL'}
      elseif($action -notin @('Create','Update','Analyze','Activate')){$reason='CHECK_OPERATION'}
      elseif($action -eq 'Activate' -and $kind -ne 'fields'){$reason='UNSUPPORTED_OPERATION'}
      elseif($action -ne 'Analyze' -and ($kind -in @('applications','offers','processes') -or ($kind -eq 'departments' -and $action -ne 'Create'))){$reason='UNSUPPORTED_OPERATION'}
      elseif($mode -ne 'Analyze' -and $action -notin @('Analyze',$mode) -and !($mode -eq 'Update' -and $action -eq 'Activate')){$reason='OPERATION_MISMATCH'}
      if($reason){
        $ops.Add((New-StudioRow ('hold'+$row.row) $kind ($row.label+' '+$row.reference) $action $row.row 'REVIEW_REQUIRED' $reason 'No save. Check row visibility, literal values, selected mode and module capabilities.' @{input=$row}))
      }else{$selected.Add($row);$rowMap[[string]$row.row]=$row}
    }
    foreach($k in $chosen){
      if($touched[$k]){continue}
      $summary=$null
      if($mode -eq 'Analyze' -and $issue -eq 'NO_API_ROWS' -and $k -notin @('values','applicationValues')){
        try{$inv=Get-ConfigurationInventory $cred $company @{kind=$k;apiCompany=$company.id}
          $summary=New-StudioRow $k $k 'Inventory' 'READ' 0 'READ_ONLY' '' ([string]$inv.items.Count+' items retrieved. No record changes.') @{items=$inv.items}
        }catch{$problem='INVENTORY_FAILED'}
      }else{$problem=$issue}
      if(!$summary){$summary=New-StudioRow $k $k 'No eligible source' 'REVIEW' 0 'REVIEW_REQUIRED' $problem 'Check API permissions and the visible API Bulk tab. Use row 1 headers and provide value parent IDs. No merged cells.' @{}}
      $ops.Add($summary)
    }
    $plan=$null
    if($selected.Count){
      $plan=New-BulkPlan $cred $company $selected.ToArray()
      $blocked=@{}
      foreach($s in $plan.steps){if($s.state -eq 'INVALID'){
        $k=Get-StudioKind $rowMap[[string]$s.source.row].kind
        $blocked[$k]=$true
        if($k -in @('fields','values')){$blocked.fields=$true;$blocked.values=$true}
      }}
      $keep=@(foreach($s in $plan.steps){
        $row=$rowMap[[string]$s.source.row];$k=Get-StudioKind $row.kind
        $action=if($s.generated){'Activate'}else{$row.mode}
        $state=switch($s.state){
          'INVALID' {'REVIEW_REQUIRED'}
          'SKIPPED_EXISTING' {'EXISTING_VERIFIED'}
          'READ_ONLY' {'READ_ONLY'}
          'PENDING' {if($blocked[$k]){'REVIEW_REQUIRED'}else{'READY'}}
          default {throw 'Unexpected API plan state.'}
        }
        $label=if($row.label){$row.label}else{$row.reference}
        $why=if($s.generated){'Dependent activation after field verification'}elseif($state -eq 'REVIEW_REQUIRED'){'Check this module and related field rows before saving.'}else{'Public API. Review identity, scope and proposed values.'}
        $code=if($state -eq 'REVIEW_REQUIRED' -and !$s.code){'MODULE_HELD'}else{$s.code}
        $ops.Add((New-StudioRow $s.id $k $label $action $s.source.row $state $code $why @{input=$row;review=$s.review;generated=$s.generated;dependsOn=$s.dependsOn}))
        if(!$blocked[$k]){$s}
      })
      $plan.steps=$keep
      if(!@($keep|Where-Object state -eq 'PENDING').Count){$plan=$null}
    }
    $digest=if($plan){Get-BulkPlanDigest $plan}else{''}
    $checks=@(foreach($k in $chosen){
      $items=@($ops|Where-Object module -eq $k)
      @{module=$k;total=$items.Count;held=@($items|Where-Object status -eq 'REVIEW_REQUIRED').Count;eligible=@($items|Where-Object status -eq 'READY').Count}
    })
    Add-SRJournal $Frame.runDir @{at=[datetime]::UtcNow.ToString('o');event='API_TIMING';tag='combined-preview';elapsedMs=$sw.ElapsedMilliseconds}
    return @{plan=$plan;digest=$digest;ops=$ops.ToArray();checks=$checks;company=$company;hash=$hash;source=$source}
}
function Invoke-StudioBatch($Frame,$Preview,$Template){
    if(!$Preview.plan){return}
    if($Frame.settings.mode -cnotin @('Create','Update') -or !$Frame.settings.apiAuthorized -or $Preview.company.id -cne (Get-SRApiIdentifier $Frame.settings) -or (Get-BulkPlanDigest $Preview.plan) -cne $Preview.digest -or (Get-FileHash -LiteralPath $Preview.source -Algorithm SHA256).Hash -ine $Preview.hash){throw 'Pre-save check failed.'}
    foreach($s in $Preview.plan.steps){
      if($s.state -ne 'PENDING'){continue}
      if($Frame.settings.policy.studio -cnotcontains $s.request.kind -or ($s.request.mode -ine $Frame.settings.mode -and !($s.request.kind -eq 'fields' -and $s.request.mode -eq 'Activate' -and ($s.generated -or $Frame.settings.mode -eq 'Update')))){throw 'Plan scope changed.'}
    }
    $cred=Read-SRPublicCredential $Frame
    if($Frame.settings.policy.apiIdentifier){Assert-SRBrowserCompany $cred $Frame.settings.tenantId}
    $marker=Join-Path $Frame.runDir 'studio-run.txt'
    $stream=[IO.File]::Open($marker,'CreateNew','Write','None')
    try{$bytes=[Text.Encoding]::ASCII.GetBytes($Preview.plan.id);$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}finally{$stream.Dispose()}
    $run=Start-BulkRun $cred $Preview.company $Preview.plan 1
    $owner=$run.owner
    $last=[datetime]::UtcNow
    while($run.status -eq 'APPROVED'){
      $delta=$null;$watch=[Diagnostics.Stopwatch]::StartNew()
      $run=Invoke-BulkStep $cred $Preview.company $run.id -Owner $owner -Delta ([ref]$delta) -WaveLimit 1
      foreach($s in $delta){
        $status=switch($s.state){
          'VERIFIED' {if($s.code -eq 'ALREADY_ACTIVE'){'EXISTING_VERIFIED'}elseif($s.request.mode -eq 'Create'){'CREATED_VERIFIED'}else{'UPDATED_VERIFIED'}}
          'UNCERTAIN' {'WRITE_UNCONFIRMED'}
          default {'VALIDATION_FAILED'}
        }
        $out=@{key=('studio-'+$s.id);module=$s.request.kind;recordId=$s.receiptId;code=$s.code;status=$status;message=('API '+$s.state+' '+$s.code);elapsedMs=$watch.ElapsedMilliseconds}
        Add-SRJournal $Frame.runDir @{event='OUTCOME';at=[datetime]::UtcNow.ToString('o');outcome=$out}
        Add-SRJournal $Frame.runDir @{event='API_TIMING';at=[datetime]::UtcNow.ToString('o');tag=$s.request.kind;elapsedMs=$watch.ElapsedMilliseconds}
      }
      if(!$delta -and $run.status -eq 'APPROVED'){throw 'Missing batch progress.'}
      if($run.status -ne 'APPROVED' -or ([datetime]::UtcNow-$last).TotalSeconds -gt 3){Write-SRReport $Frame $null $Template;$last=[datetime]::UtcNow}
    }
    if($run.status -cne 'COMPLETE'){throw 'Reconcile the API checkpoint before further writes.'}
}

function Stop-StudioPlan($Frame,$Template,$Reason,$Preview=$null){
 # A transport exception can occur after intent is stored and before OUTCOME is journalled.
 $pending=@{};$unknown=$false
 if($Preview -and $Preview.plan -and (Test-Path -LiteralPath (Join-Path $Frame.runDir 'studio-run.txt'))){
   try{
     $state=Read-BulkState $Preview.company $Preview.plan.id -VerifyPlan
     foreach($step in $state.steps){$pending[('studio-'+$step.id)]=$step.state}
   }catch{$unknown=$true}
 }
 $report=Get-SRReport $Frame.runDir $Frame
 foreach($record in $report.records){
   if($record.status -ne 'PENDING'){continue}
   $record.status='CANCELLED';$record.message=$Reason
   if($Preview -and $record.key -like 'studio-*' -and ($unknown -or $pending[$record.key] -ne 'PENDING')){
     $record.status='WRITE_UNCONFIRMED';$record.code='CHECK_API_CHECKPOINT'
   }
 }
 Write-SRAtomic (Join-Path $Frame.runDir 'report.json') (ConvertTo-Json -InputObject $report -Depth 100 -Compress)
 Write-SRReport $Frame $null $Template -Final
}
