"""Read-only comparison of exported LibraryLookupEngine pages in one offline Chrome document."""
import sys,os,json,base64,tempfile,subprocess,re
from pathlib import Path
from pad_text import literals
programs=[]
for file in sys.argv[1:]:
 page=Path(file).read_text(encoding='ascii')
 code=next(v for a,b,v in literals(page) if 'function guard(tenantId,target)' in v)
 programs.append(code)
js=r"""
const base=new URL('https://www.smartrecruiters.com/settings/screening-questions/library');
const tenant='dev123',text='Test team (dev123)',good='<span>'+text+'</span>';
const identities=[
 {id:tenant,target:null},
 {id:tenant,target:{kind:'VISIBLE_TENANT_ID',confirmed:true,label:text}},
 {id:'',target:{kind:'VISIBLE_TEST_LABEL',testConfirmed:true,label:'Sandbox'}},
];
const scenarios=[
 ['valid ID',0,good,true],
 ['valid banner',1,good,true],
 ['visible label',2,'<b>Sandbox</b>',true],
 ['wrong ID',0,'Test team (dev456)',false],
 ['different banner',1,'Other team (dev123)',false],
 ['wrong host',0,good,false,'https://other.invalid/settings/'],
 ['login route',0,good,false,'https://www.smartrecruiters.com/login'],
 ['sign-in prompt',0,good+'<input type=password>',false],
 ['expired',0,good+'<div role=alert>Session expired</div>',false],
 ['blocking modal',0,good+'<dialog open>Confirm</dialog>',false],
 ['nonstandard port',0,good,false,'https://www.smartrecruiters.com:8443/settings/'],
 ['hidden ID',0,'<span hidden>'+text+'</span>',false],
 ['hidden banner',1,'<span hidden>'+text+'</span>',false],
 ['hidden label',2,'<span hidden>Sandbox</span>',false],
 ['hidden test prefix',0,'<span hidden>Test team </span>(dev123)',false],
 ['CSS-hidden banner',1,'<span style="display:none">'+text+'</span>',false]
];
const report=programs.map(program=>{
 const failures=[];
 for(const [name,index,body,expected,url] of scenarios){
  document.querySelector('main').innerHTML='<section style="width:200px;height:60px">'+body+'</section>';
  const source=program.replace('%IdentityPacket%',btoa(JSON.stringify(identities[index])));
  const execute=Function('location',source+';return ExecuteScript();');
  const actual=execute(url?new URL(url):base);
  if((actual==='READY')!==expected)failures.push([name,actual]);
 }
 return {cases:scenarios.length,failures};
});
document.body.textContent=JSON.stringify(report);
"""
with tempfile.TemporaryDirectory(prefix='guard-compare-') as td:
 path=Path(td)/'compare.html'
 path.write_text('<!doctype html><meta charset="utf-8"><body><main></main><script>const programs='+json.dumps(programs).replace('<',r'\u003c')+';\n'+js+'\n</script></body>',encoding='utf8')
 flags=['--headless','--disable-background-networking','--disable-extensions','--no-first-run','--no-default-browser-check','--disable-sync','--disable-component-update','--disable-gpu','--host-resolver-rules=MAP * ~NOTFOUND','--user-data-dir='+str(Path(td)/'profile'),'--dump-dom',path.as_uri()]
 result=subprocess.run([os.environ['GUARD_CHROME'],*flags],capture_output=True,timeout=55,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0),check=True)
 data=json.loads(re.search(r'<body>(\[.*?\])</body>',result.stdout.decode('utf8','replace')).group(1))
 for page,row in zip(sys.argv[1:],data):
  print(Path(page).resolve().parents[1].name,row)
 assert not data[-1]['failures']
