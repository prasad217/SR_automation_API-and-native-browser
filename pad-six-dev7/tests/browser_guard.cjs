const {JSDOM}=require('jsdom'),assert=require('node:assert/strict');
const {wrapped,tests}=JSON.parse(require('fs').readFileSync(0,'utf8'));
let pass=0, syntax=0;
for(const [source,label,ending] of tests){
 let fn;
 try{fn=Function('location','document','getComputedStyle',source+';return ExecuteScript()')}
 catch(e){if(!wrapped && e instanceof SyntaxError && ending!=="''"){syntax++;continue}throw e}
 const dom=new JSDOM('<body><div id="banner"></div></body>',{url:'https://www.smartrecruiters.com/settings/screening-questions/library'});
 const w=dom.window,d=w.document,banner=d.getElementById('banner');
 w.HTMLElement.prototype.getClientRects=function(){return this.hidden?[]:[{}]};
 // jsdom omits layout. Mirror rendered text for this simple fixture, then also test in Chrome.
 Object.defineProperty(w.HTMLElement.prototype,'innerText',{get(){
  const clone=this.cloneNode(true);clone.querySelectorAll('[hidden],script,style').forEach(e=>e.remove());return clone.textContent;
 }});
 const run=()=>fn(w.location,d,w.getComputedStyle.bind(w));
 function check(expected){let actual=run();assert.equal(typeof actual,'string');assert.equal(actual==='READY',expected,actual);pass++}
 banner.textContent=label;check(true);
 banner.textContent='Different tenant Test (wrongid)';check(false);
 banner.textContent='';check(false);
 banner.textContent=label;
 dom.reconfigure({url:'https://example.org/settings/'});check(false);
 dom.reconfigure({url:'https://www.smartrecruiters.com/login'});check(false);
 dom.reconfigure({url:'https://www.smartrecruiters.com/settings/screening-questions/library'});
 for(const html of ['<input type=password>','<section role=alert>Session expired</section>','<div role=alertdialog>Dialog</div>']){
  d.body.insertAdjacentHTML('beforeend',html);check(false);d.body.lastElementChild.remove()
 }
 banner.remove();d.body.appendChild(d.createElement('div')).attachShadow({mode:'open'}).append(banner);check(true);
 w.close()
}
assert.equal(syntax,wrapped?0:6);assert.equal(pass,wrapped?81:27);
console.log({wrapped,syntaxErrors:syntax,checksPassed:pass});
