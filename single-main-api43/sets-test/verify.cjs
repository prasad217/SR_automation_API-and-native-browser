const fs=require('fs'),assert=require('assert/strict'),vm=require('vm'),crypto=require('crypto'),path=require('path'),os=require('os'),z=require('zlib');
const dir=fs.mkdtempSync(path.join(os.tmpdir(),'transfer-test-'));
const ps=process.env.PWSH||'pwsh',root='SR_Universal/Runtime/v1.4.5-api4.3-fast2/';
const env={...process.env,LOCALAPPDATA:process.cwd()};
const run=(...args)=>require('child_process').execFileSync(ps,['-NoProfile','-NonInteractive',...args],{env,encoding:'utf8'});
const call=(name,...args)=>JSON.parse(run('-Command','& '+[root+name+'.ps1',dir,...args].map(x=>"'"+x.replaceAll("'","''")+"'").join(' ')));
const id='a'.repeat(32),nonce='b'.repeat(32),cp=dir+'/checkpoint.json';
const f={bridge:true,version:'1.3.3',runId:'fixture',contextFile:'fixture',contextHash:'fixture',runDir:dir,settings:{modules:[]},phase:'DISCOVER',cursor:0,trace:[{nonce,request:{tag:'fixture',method:'GET'},response:null}]};
const save=()=>fs.writeFileSync(cp,JSON.stringify(f));
const b64=o=>Buffer.from(JSON.stringify(o)).toString('base64');
(async()=>{
run('-Command',"$ErrorActionPreference='Stop';Get-ChildItem "+root+"*.ps1 | ForEach-Object {$e=$null;[void][Management.Automation.Language.Parser]::ParseFile($_.FullName,[ref]$null,[ref]$e);if($e){throw $e[0]}}");
save();
const packet=call('DispatchRequest_DispatchPacketJson');
assert.equal(packet.status,'READY',packet.message);
const code=packet.script.replace('const r=JSON.parse(__SRPadDispatch());','calls++;const r={responseB64:globalThis.value};');
for(const size of [1,25000,90000]){
 const obj={status:200,body:{text:'λ🧪'.repeat(size)+crypto.randomBytes(Math.floor(size/2)).toString('hex')}};
 const c={crypto:crypto.webcrypto,Response,Blob,CompressionStream,Uint8Array,atob,btoa,window:{},value:b64(obj),calls:0};
 const poll=vm.runInNewContext(code+';ExecuteScript',c);
 let meta;for(let i=0;i<100;i++){meta=JSON.parse(poll());if(!meta.pending)break;await new Promise(r=>setTimeout(r,10))}
 assert(!meta.pending);assert.equal(c.calls,1);
 const wire=meta.inlineB64||c.window.__SRPadOutput.value;
 console.log(c.value.length,wire.length);
 if(size===1){assert.equal(wire,c.value);continue;}
 assert(wire.startsWith('GZ01'));poll();assert.equal(c.calls,1);
 if(size!==90000)continue;
 const put=val=>fs.writeFileSync(dir+'/transport-response-'+meta.id+'.b64',val);
 const receive=()=>call('DispatchRequest_ControlJson',meta.id,'response',wire.length+'',meta.lastIndex+'','',nonce,'True');
 put(wire.slice(0,36)+'0'.repeat(64)+wire.slice(100));assert.equal(receive().status,'ERROR');
 put(wire.replace(nonce,id));assert.equal(receive().status,'ERROR');
 put(wire);let result=receive();assert.equal(result.status,'CONTINUE',result.message);
 assert.deepEqual(JSON.parse(fs.readFileSync(cp)).trace[0].response,obj);
 assert.equal(receive().status,'ERROR');
}
const packet2=call('LibraryLookupEngine_LibraryPacketJson','2');
assert.equal(packet2.status,'READY',packet2.message);
const sample=JSON.parse(fs.readFileSync(cp));
const browser={window:{},Blob,Response,CompressionStream,DecompressionStream,atob,btoa,TextDecoder,Uint8Array,unescape,encodeURIComponent,mockTick:frame=>({kind:'REQUEST',frame,request:{tag:'next',method:'GET',write:false}})};
if(packet2.lastIndex>=0){
 const raw=fs.readFileSync(dir+'/transport-frame-'+packet2.id+'.b64','ascii');
 browser.window.__SRPadFrame={id:packet2.id,length:raw.length,parts:raw.match(/.{1,65536}/g)};
}
vm.runInNewContext(packet2.script.replace('return encode(SRBridge.tick(frame))','return encode(mockTick(frame))')+';ExecuteScript()',browser);
for(let i=0;i<100&&browser.window.__srTransfer.result.status==='WAIT';i++)await new Promise(r=>setTimeout(r,10));
const info=browser.window.__srTransfer.result;assert.equal(info.status,'READY',info.message);
if(info.lastIndex>=0){const o=JSON.parse(Buffer.from(z.gunzipSync(Buffer.from(browser.window.__SRPadOutput.value,"base64")).toString(),"base64"));console.log(o.kind,o.error,o.frame.bridge,o.frame.trace.length)}
console.log(info.lastIndex,info.codec,info.length,sample.bridge,sample.trace[0].nonce);const compact=JSON.parse(Buffer.from(info.inlineB64,'base64'));
assert.deepEqual(compact.frame.receipts,[nonce]);assert.deepEqual(compact.frame.trace,[]);
console.log('Tick Base64 chars',b64(sample).length,'to',info.length);
const step=compact;
const submit=()=>{const val=b64(step);return call('ReportEngine_ControlJson',id,'tick',String(val.length),'-1',val,'3','plain',id)};
step.frame.receipts=[id];assert.equal(submit().status,'ERROR');
step.frame.receipts=[nonce];const res=submit();assert.notEqual(res.status,'ERROR',res.message);
const trace=JSON.parse(fs.readFileSync(cp)).trace;assert.equal(trace.length,2);assert(trace[0].response.body.text.length>90000);assert.equal(trace[1].request.tag,'next');
console.log('PowerShell and browser wrapper checks passed');
})().finally(()=>fs.rmSync(dir,{recursive:true,force:true}));
