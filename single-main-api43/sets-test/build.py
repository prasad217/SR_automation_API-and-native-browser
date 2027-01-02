from extract import *
version='v1.4.5-api4.3-fast2'
new=P('SR_Universal/Runtime')/version
new.mkdir(parents=True,exist_ok=True)
def edit(n,t):
 global s
 b=t.replace('\r\n','\n').replace('\n','\r\n').encode()
 s=s.replace(h(files[n]),h(b))
 (new/n).write_bytes(b)
def move(t):return t.replace('v1.4.5-api4.3',version)
s=move(s)
deps={}
for n in ['LibraryLookupEngine.js','DispatchRequest.js']:
 t=files[n].decode()
 if n.startswith('Library'):
  t=t.replace("else check(findFresh('fresh-duplicate')","else if(op.module!=='question_sets')check(findFresh('fresh-duplicate')")
  t=t.replace("const conflict=setWriteConflict(expected,freshSets,op.baseline);","if(!op.baseline)check(!freshSets.some(q=>key(q.name)===key(o.name)),'DUPLICATE_CONFLICT','A matching identity appeared after preflight.');const conflict=setWriteConflict(expected,freshSets,op.baseline);")
  t=t.replace("null,tag),'Fresh Screening dependencies'","null,tag,'browser',false,[...new Set(expected.questionAssignments.map(a=>a.id))]),'Fresh Screening dependencies'")
  t=t.replace("transport='browser',write=false)=>{","transport='browser',write=false,dependencyIds)=>{").replace("const request={method,path,body,tag,transport,write,tenantId:","const request={method,path,body,tag,transport,write,...(dependencyIds?{dependencyIds}:{}),tenantId:")
  t=t.replace('d193d5554f0938eaa27f9e86a3fd0f94e8135b3860405197373bfb2f676fc80d',h(t.encode()))
 else:
  t=t.replace("const response=SRBrowser.dispatch(","let response=SRBrowser.dispatch(").replace("return JSON.stringify({pending:response.status===102", """
if(response.status===200&&request.method==='GET'&&request.path==='/settings/api/screening-questions'&&
 ['pre-set-question-dependencies','pre-activation-question-dependencies'].includes(request.tag)&&
 Array.isArray(request.dependencyIds)&&request.dependencyIds.length&&request.dependencyIds.every(id=>typeof id==='string'&&id)){
 const wanted=new Set(request.dependencyIds);
 const body=response.body,rows=Array.isArray(body)?body:body?.content;
 if(Array.isArray(rows)&&rows.every(q=>q&&typeof q.id==='string'&&q.id)){
  const subset=rows.filter(q=>wanted.has(q.id));
  response={...response,body:Array.isArray(body)?subset:{...body,content:subset}};
 }
}
return JSON.stringify({pending:response.status===102""")
 assert t!=files[n].decode()
 edit(n,t)
 deps[h(files[n])]=h((new/n).read_bytes())
for n,b in files.items():
 if n.endswith('.js'):continue
 if not n.endswith('.ps1') or n=='windows.ps1':(new/n).write_bytes(b);continue
 t=move(b.decode())
 for old,digest in deps.items():t=t.replace(old,digest)
 if n=='DispatchRequest_DispatchPacketJson.ps1':
  t=t[:t.index("\n'@\r\n$wrapper")]+r"""
function receive(id,nonce){
 const prev=window.__srFastResponse,pending='{"pending":true}';
 if(prev&&prev.id===id)return prev.result||pending;
 const r=JSON.parse(__SRPadDispatch());
 if(r.pending)return pending;
 const value=r.responseB64;
 const finish=x=>JSON.stringify({pending:false,...__SRPadMeta(x,id)});
 if(value.length<=12000||typeof CompressionStream!=='function'||!globalThis.crypto?.subtle)return finish(value);
 if(value.length>67108864)throw Error('Response too large');
 const state=window.__srFastResponse={id,result:null};
 (async()=>{
  const bytes=Uint8Array.from(atob(value),c=>c.charCodeAt(0));
  const stream=new Blob([bytes]).stream().pipeThrough(new CompressionStream('gzip'));
  const packed=new Uint8Array(await new Response(stream).arrayBuffer());
  if(window.__srFastResponse!==state)return;
  if(100+4*Math.ceil(packed.length/3)>=value.length){state.result=finish(value);return;}
  const digest=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',bytes)),v=>v.toString(16).padStart(2,'0')).join('');
  if(window.__srFastResponse!==state)return;
  const chunks=['GZ01',nonce,digest];
  for(let i=0;i<packed.length;i+=24576)chunks.push(btoa(String.fromCharCode(...packed.subarray(i,i+24576))));
  state.result=finish(chunks.join(''));
 })().catch(()=>{if(window.__srFastResponse===state)state.result=finish(value);});
 return pending;
}
'@
if($pending.nonce -cnotmatch '^[a-f0-9]{32}$'){throw 'Invalid pending nonce'}
$wrapper="return receive('"+$id+"','"+$pending.nonce+"');}"
"""+t[t.index("@{status='READY';id="):]
 if n=='DispatchRequest_ControlJson.ps1':
  t=t.replace('$result=Invoke-SRCompleteRequest',r"""$wireChars=$response.Length
if($response.StartsWith('GZ01')){
 if($wireChars -le 100 -or $response.Substring(4,32) -cne $padPendingNonce){throw 'Wrong receipt nonce'}
 $expected=$response.Substring(36,64)
 $inputStream=[IO.MemoryStream]::new([Convert]::FromBase64String($response.Substring(100)),$false)
 $gz=[IO.Compression.GZipStream]::new($inputStream,[IO.Compression.CompressionMode]::Decompress)
 $raw=[IO.MemoryStream]::new()
 $sha=[Security.Cryptography.SHA256]::Create()
 try{
  $block=New-Object byte[] 65536
  while(($count=$gz.Read($block,0,$block.Length)) -gt 0){
   if($raw.Length+$count -gt 50331648){throw 'Expanded receipt too large'}
   $raw.Write($block,0,$count)
  }
  $bytes=$raw.ToArray()
  if(([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','') -ine $expected){throw 'Receipt digest differs'}
  $response=[Convert]::ToBase64String($bytes)
 }finally{$sha.Dispose();$raw.Dispose();$gz.Dispose();$inputStream.Dispose()}
}
$result=Invoke-SRCompleteRequest""").replace("$result.frameB64=''", """try{Add-SRJournal $dir @{at=[DateTime]::UtcNow.ToString('o');event='TRANSFER_STATS';wireChars=$wireChars;plainChars=$response.Length;chunks=([int]$padReceiveLastIndex+1)}}catch{}
$result.frameB64=''""")
 if n=='LibraryLookupEngine_LibraryPacketJson.ps1':
  t=t.replace('const tick=__SRPadTick(context||frame);',"""let tick=__SRPadTick(context||frame);
  if(tick.length>12000){
   const step=JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(tick),c=>c.charCodeAt(0))));
   const f=step.frame;
   if(['REQUEST','OUTCOME'].includes(step.kind)&&f?.bridge&&f.trace?.length&&f.trace.every(x=>x.response&&/^[a-f0-9]{32}$/.test(x.nonce))){
    f.receipts=f.trace.map(x=>x.nonce);f.trace=[];
    tick=btoa(unescape(encodeURIComponent(JSON.stringify(step))));
   }
  }""")
 if n=='ReportEngine_ControlJson.ps1':
  t=t.replace("$template=[IO.File]",r"""if($null -ne $tick.frame.receipts){
 $ids=@($tick.frame.receipts)
 $saved=@($disk.trace)
 if($tick.kind -notin @('REQUEST','OUTCOME') -or !$tick.frame.bridge -or $tick.frame.phase -cne $disk.phase -or $tick.frame.workerId -cne $disk.workerId -or $tick.frame.contextHash -cne $disk.contextHash -or !$ids.Count -or $ids.Count -ne $saved.Count){throw 'Checkpoint trace identity differs'}
 for($j=0;$j -lt $ids.Count;$j++){
  if($ids[$j] -cnotmatch '^[a-f0-9]{32}$' -or $ids[$j] -cne $saved[$j].nonce -or $null -eq $saved[$j].response){throw 'Missing or stale receipt'}
 }
 $tick.frame.trace=$saved
 $tick.frame.PSObject.Properties.Remove('receipts')
 $b64=ConvertTo-SRB64 $tick
}
$template=[IO.File]""")
 edit(n,t)
buf=io.BytesIO()
with zipfile.ZipFile(buf,'w') as a:
 for n in files:a.writestr(zipfile.ZipInfo(n),(new/n).read_bytes(),compress_type=zipfile.ZIP_DEFLATED,compresslevel=9)
binary=buf.getvalue()
start=s.index('    SET BundleOffset TO 0')
end=s.index("    SET BundlePart TO $"+chr(39)*6,start)
block=s[start:s.index('    SET BundleOffset TO 5400',start)]
s=s[:start]+''.join(block.replace('Offset TO 0','Offset TO '+str(i)).replace(parts[0],base64.b64encode(binary[i:i+5400]).decode()) for i in range(0,len(binary),5400))+s[end:]
s=s.replace(h(data),h(binary))
assert b''.join(map(base64.b64decode,re.findall(pat,s)))==binary
assert all(h((new/n).read_bytes()) in s for n in files)
P('MAIN_SETS_TEST.txt').write_bytes(s.replace('\n','\r\n').encode())
