# Only the first request was pending on disk. Validate the additional GETs
# before appending them to that same guarded checkpoint. Never accept a write.
function Test-SRGroupRead($q){
 if($q.method -cne 'GET' -or $q.transport -cne 'browser' -or $q.write -isnot [bool] -or $q.write -or $q.internalApproved -isnot [bool] -or !$q.internalApproved -or $null -ne $q.body){return $false}
 switch -CaseSensitive -Regex ([string]$q.tag){
  '^(question-inventory|pre-set-question-dependencies)$' {return $q.path -ceq '/settings/api/screening-questions'}
  '^(set-inventory|fresh-set-constraints)$' {return $q.path -ceq '/settings/api/criteria-question-sets'}
  '^(organization-fields|fresh-organization-fields)$' {return $q.path -ceq '/backoffice/web/criteria/fields?includeInactive=true&useLegacyCriteriaKeys=true&providePermittedInfo=false'}
  '^org-values:([A-Za-z0-9_-]+):0$' {return $q.path -ceq ('/backoffice/web/criteria/'+$Matches[1]+'/values?applyCriteriaAvailability=false')}
 }
 return $false
}
function Set-SRBrowserReceipt($Frame,$Pending,$Response,[bool]$RequireReceipt){
 $meta=$Response.padReceipt
 if($RequireReceipt -and $null -eq $meta){throw 'Missing browser receipt binding.'}
 $extra=@()
 if($null -ne $meta){
  if($meta.nonce -cne $Pending.nonce -or $meta.extra -isnot [array] -or $meta.ms -isnot [array] -or $meta.extra.Count -gt 3 -or $meta.ms.Count -ne (1+$meta.extra.Count)){throw 'Invalid grouped receipt.'}
  $extra=@($meta.extra)
  $Response.PSObject.Properties.Remove('padReceipt')
 }
 $first=$Pending.request
 if($extra.Count -and (!(Test-SRGroupRead $first) -or $Frame.settings.modules -cnotcontains 'question_sets' -or $Frame.reconcile -or @($Frame.trace|Where-Object{$_.request.write}).Count)){throw 'Invalid grouped read boundary.'}
 $seen=@{}
 $seen[$first.tag]=$true
 $prior=$Response
 $new=@()
 foreach($row in $extra){
  $q=$row.request
  if(!$q -or !$row.response -or $prior.status -ne 200 -or !(Test-SRGroupRead $q) -or $seen.ContainsKey($q.tag) -or $q.tenantId -cne $first.tenantId -or
     (ConvertTo-Json -InputObject $q.target -Depth 8 -Compress) -cne (ConvertTo-Json -InputObject $first.target -Depth 8 -Compress)){throw 'Grouped receipt contains an unexpected request.'}
  $seen[$q.tag]=$true
  $new+=[pscustomobject]@{request=$q;response=$row.response;nonce=[Guid]::NewGuid().ToString('N')}
  $prior=$row.response
 }
 $Pending.response=$Response
 if($new.Count){$Frame.trace=@($Frame.trace)+$new}
 $i=0
 foreach($entry in (@($Pending)+$new)){
  $event=@{at=[DateTime]::UtcNow.ToString('o');event='REQUEST_RECEIPT';tag=$entry.request.tag;http=$entry.response.status;write=$entry.request.write}
  if($meta){
   $ms=[int]$meta.ms[$i]
   if($ms -lt 0){throw 'Invalid browser timing.'}
   $event.browserMs=$ms;$event.groupSize=1+$new.Count;$event.position=$i+1
  }
  Add-SRJournal $Frame.runDir $event
  $i++
 }
}
