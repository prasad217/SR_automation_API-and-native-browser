'use strict';
function verify(doc,win,fixture){
 const {scripts,banner,label}=fixture;
 const loc=new URL('https://www.smartrecruiters.com/settings/screening-questions/library');
 const root=doc.querySelector('main');
 let n=0;
 function check(name,expected,html='<p>DEV tenant (demo123)</p>',url=loc,shadow=false){
  root.replaceChildren();
  const container=doc.createElement('section');root.append(container);
  const scope=shadow?container.attachShadow({mode:'open'}):container;
  scope.innerHTML=html;
  const fn=Function('document','location','getComputedStyle',scripts[name]+'\nreturn ExecuteScript();');
  const value=fn(doc,url,win.getComputedStyle.bind(win));
  if(typeof value!=='string'||!value.startsWith(expected)||value==='[object Object]')throw Error('case '+(n+1)+' expected '+expected+' got '+String(value));
  n++;
 }
 const good='<p>DEV tenant (demo123)</p>';
 check('bare','READY');
 check('bare','READY',good,loc,true);
 check('bare','Expected ID missing','<p>DEV tenant (demo999)</p>');
 check('bare','ID found in parentheses','<p>ACME (demo123)</p>');
 check('bare','Only a standalone','<p>demo123</p>');
 check('bare','Expected ID missing','<p hidden>DEV tenant (demo123)</p>');
 check('banner','Approved tenant banner changed','<div><span hidden>'+banner+'</span></div>');
 check('label','Approved visible test environment label changed','<span hidden>'+label+'</span>');
 check('bare','Authentication required',good+'<input type="password">');
 check('bare','Authentication or permission',good+'<div role="alert">Access denied</div>');
 check('bare','Blocking dialog',good+'<dialog open>Continue</dialog>');
 check('bare','Wrong origin',good,new URL('https://other.invalid/settings/'));
 check('bare','Wrong origin',good,new URL('https://www.smartrecruiters.com:444/settings/'));
 check('bare','Wrong origin',good,new URL('http://www.smartrecruiters.com/settings/'));
 check('bare','Wrong origin',good,new URL('https://www.smartrecruiters.com/login'));
 check('banner','READY','<div>'+banner+'</div>');
 check('banner','Approved tenant banner changed',good);
 check('unconfirmed','Unable to confirm','<div>'+banner+'</div>');
 check('label','READY','<span>'+label+'</span>');
 check('label','Approved visible test environment label changed',good);
 check('unknown','Unable to confirm');
 check('broken','IDENTITY_DECODE');
 check('probe','SETTINGS_SCRIPT_OK');
 check('probe','CHECK_HOST',good,new URL('https://other.invalid/'));
 check('probe','CHECK_SETTINGS_ROUTE',good,new URL('https://www.smartrecruiters.com/login'));
 return 'PASS '+n+' browser guard and diagnostic cases';
}
if(typeof document==='undefined'){
 const {JSDOM}=require('jsdom');
 const dom=new JSDOM('<main></main>');
 const win=dom.window;
 Object.defineProperty(win.HTMLElement.prototype,'innerText',{get(){
  const clone=this.cloneNode(true);clone.querySelectorAll('[hidden],script,style').forEach(e=>e.remove());return clone.textContent;
 }});
 win.Element.prototype.getClientRects=function(){return this.isConnected&&!this.hidden?[{}]:[]};
 console.log(verify(win.document,win,JSON.parse(require('fs').readFileSync(0,'utf8')))+' in jsdom');
 win.close();
}else{
 document.body.textContent=verify(document,window,payload)+' in headless Chrome';
}
