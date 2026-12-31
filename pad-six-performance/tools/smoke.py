"""Follow the generated global control flow with deterministic external-action stubs.
No Power Automate installation, UI, browser session, network or user data required.
"""
import json,re
from check_pages import ROOT, NAMES, actions, boundary, literals, PSLINE
from collections import Counter

class Stop(Exception): pass
class Break(Exception): pass

class Trial:
    def __init__(self,case):
        self.case=case
        self.state={}
        self.events=[]
        self.calls=Counter()
        self.pages={n:actions((ROOT/'pages'/(n+'.txt')).read_text()) for n in NAMES}
    def value(self,t):
        if t.startswith('$'):
            val=next(literals(t))[2]
            return re.sub('%([A-Za-z0-9_]+)%',lambda m:str(self.state[m[1]]),val)
        if t in ['True','False']:return t=='True'
        if t.isdecimal():return int(t)
        if '[' in t:
            name,prop=re.fullmatch(r"(\w+)\['(\w+)'\]",t).groups()
            return self.state[name][prop]
        return self.state[t]
    def powershell(self):
        s=self.state
        text=s['LocalScriptText']
        ready={'status':'READY'}
        step=s['SixMode']
        assert step!='CheckPages'
        if step!='Run':
            self.events.append(step)
            if step=='Inspect' and self.case=='cold':return dict(status='PREPARE',token='1'*32)
            if step=='Stage':
                assert int(s['BundleOffset'])==16200*(self.events.count('Stage')-1)
                assert s['BundlePart'] in text
                return dict(status='STAGED')
            return ready
        if 'WorkbookReader_BootJson.ps1' in text:
            self.events.append('boot')
            if self.case=='cancel':return {'status':'CANCELLED'}
            if self.case=='empty':return None
            return dict(**ready,apiOnly=self.case=='api',frameB64='e30=',runDir='run',targetUrl='settings',plannerUrl='planner')
        if 'LibraryLookupEngine_BootSyncJson.ps1' in text:return ready
        if '$identity=' in text:return 'e30='
        if 'BROWSER_GUARD' in text:return 'HALTED'
        if 'LibraryLookupEngine_LibraryPacketJson.ps1' in text:
            self.events.append('plan')
            return dict(**ready,recheck=self.case=='rehydrate' and s['EngineCycle']==2,id='a'*32,hash='hash',length=1,lastIndex=1 if self.case=='chunk' else -1,script='analysis')
        if 'LibraryLookupEngine_UploadJson.ps1' in text:return dict(**ready,script='upload')
        if '_AppendJson.ps1' in text:
            self.events.append('append:'+s['ReceiveKind'])
            return ready
        if 'ReportEngine_ControlJson.ps1' in text:
            self.events.append('report')
            seq=['CONTINUE','COMPLETE'] if self.case=='api' else ['REQUEST','CONTINUE','COMPLETE']
            status=seq[s['EngineCycle']-1]
            if status=='REQUEST':self.events.append('prepareDispatch')
            return dict(status=status,frameB64='',dispatch=dict(**ready,nonce='b'*32,script='dispatch'))
        if 'DispatchRequest_DispatchPacketJson.ps1' in text:
            self.events.append('prepareDispatch')
            return dict(**ready,nonce='b'*32,script='dispatch')
        if 'DispatchRequest_ControlJson.ps1' in text:
            self.events.append('receipt')
            assert s['PendingNonce']=='b'*32
            if self.case=='timeout':
                assert s['ResponseReady'] is False
                return dict(status='ERROR',message='uncertain')
            assert s['ResponseReady'] is True
            return dict(status='CONTINUE',frameB64='')
        raise AssertionError(text[:60])
    def browser(self,name):
        self.events.append(name)
        packet=dict(id='a'*32,length=12004 if self.case=='chunk' else 4,
                    lastIndex=1 if self.case=='chunk' else -1,inlineB64='e30=')
        if name=='VerifyBrowser':return 'BLOCK' if self.case=='mismatch' else 'READY'
        if name=='UploadScript':return 'OK'
        if name=='LibraryScript':return 'STARTED'
        if name=='TransferPoll':return json.dumps(dict(**packet,status='READY',codec='plain'))
        if name=='DispatchScript':
            return json.dumps(dict(**packet,pending=self.case=='timeout' or self.state['PollIndex']==1))
        if name=='ReceiveScript':return 'YQ=='
        raise AssertionError(name)
    def block(self,code):
        pos=0
        while pos<len(code):
            line=code[pos]
            pos+=1
            op=line.split()[0]
            if op=='SET':
                field,arg=line[4:].split(' TO ',1)
                self.state[field]=self.value(arg)
            elif op=='CALL':
                name=line[5:]
                self.calls[name]+=1
                self.block(self.pages[name])
            elif op in ('IF','LOOP'):
                alt,end=boundary(code,pos-1)
                if op=='IF':
                    a,cmp,b=line[3:-5].split(' ',2)
                    a,b=self.value(a),self.value(b)
                    yes={'=':lambda:a==b,'<>':lambda:a!=b,'>=':lambda:a>=b}[cmp]()
                    if yes:self.block(code[pos:alt or end])
                    elif alt:self.block(code[alt+1:end])
                else:
                    _,counter,_,start,_,stop,_,step=line.split()
                    for i in range(int(start),self.value(stop)+1,int(step)):
                        assert i<700,'Loop did not converge'
                        self.state[counter]=i
                        try:self.block(code[pos:end])
                        except Break:break
                pos=end+1
            elif line=='EXIT LOOP':raise Break
            elif op=='EXIT':raise Stop(line)
            elif line==PSLINE:
                val=self.powershell()
                self.state['PowershellOutput']='' if val is None else val if isinstance(val,str) else json.dumps(val)
            elif op=='Variables.ConvertJsonToCustomObject':
                _,_,src,_,dest=line.split()
                self.state[dest]=json.loads(self.state[src])
            elif op=='WebAutomation.ExecuteJavascript':
                _,_,browser,_,src,_,dest=line.split()
                assert self.state[browser] and self.state[src]
                self.state[dest]=self.browser(src)
            elif op.endswith('.AttachToChromeByUrl'):
                self.state['Browser']=self.value(line.split('TabUrl: ')[1].split(' AttachTimeout:')[0])
            elif op.endswith('.GoToWebPage'):self.events.append('navigate')
            elif op=='Display.ShowMessageDialog.ShowMessage':self.events.append('result')
            elif op!='WAIT':raise AssertionError(line[:80])
    def run(self):
        try:self.block(self.pages['Main'])
        except Stop as exc:return str(exc)
        return 'OK'

if __name__=='__main__':
    if not __debug__:raise SystemExit('Run without -O')
    for n in NAMES[:-1]:
        for replacement in ([],Trial('warm').pages[NAMES[(NAMES.index(n)+1)%5]]):
            trial=Trial('warm')
            trial.pages[n]=replacement
            assert n in trial.run() and not trial.events
    for case in ('warm','cold','rehydrate','chunk','api','cancel','empty','mismatch','timeout'):
        t=Trial(case)
        out=t.run()
        e=Counter(t.events)
        assert e['boot']==1 and e['Inspect']==1
        assert e['Stage']==(9 if case=='cold' else 0)
        assert e['Finish']==(1 if case=='cold' else 0)
        if case in ('cancel','empty','mismatch','timeout'):
            assert out.startswith('EXIT Code: '+('0' if case=='cancel' else '1')),(case,out)
            if case=='timeout':assert e['prepareDispatch']==e['receipt']==1 and e['DispatchScript']==160
            else:assert e['plan']==e['prepareDispatch']==0
        else:
            assert out=='OK' and t.state['StatusText']=='COMPLETE' and e['result']==1
            if case=='api':assert e['prepareDispatch']==e['navigate']==e['VerifyBrowser']==0
            else:assert e['prepareDispatch']==e['receipt']==1 and e['plan']==e['report']==3
            if case=='rehydrate':assert e['VerifyBrowser']==2
            if case=='chunk':assert e['UploadScript']==6 and e['append:response']==2 and e['append:tick']==6
    print('PASS: 10 empty/swapped-page scenarios and 9 stubbed control-flow scenarios')
