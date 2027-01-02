"""Generate pasteable global subflows from the reviewed sets-test build. No network."""
from pathlib import Path
from hashlib import sha256
import sys, re
ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0,str(ROOT.parent / 'pad-universal/tests'))
from pad_text import literal, literals, mask
BASE = ROOT.parent / 'single-main-api43/sets-test/MAIN_SETS_TEST.txt'
INPUT_HASH = '3ed330e31874d402c383f054addbb131fd192fa3fd45e1773d23efe4d48ddae2'
from upgrade import patch
STAMP = 'Six44-' + sha256(b''.join(p.read_bytes().replace(b'\r\n',b'\n') for p in [ROOT/'tools'/'upgrade.py',Path(__file__),*sorted((ROOT/'src').glob('*.*'))])).hexdigest()[:12]
# Name, original first/last action lines, and how many 7200-char parts to carry.
# The bootstrap writes these in strict byte-offset order only on a cold start.
WORK = [('WorkbookReader',990,1003,7), ('LibraryLookupEngine',1019,1214,5),
        ('DispatchRequest',1235,1300,7), ('ReportEngine',1215,1233,7)]
NAMES = ['RuntimeSetup'] + [w[0] for w in WORK] + ['Main']
FOOTER = '# [ControlRepository][PowerAutomateDesktop]'

def crlf(text):
    return text.replace('\r\n','\n').replace('\n','\r\n').encode('utf-8')

def readbase(p):
    text = Path(p).read_text(encoding='utf-8')
    if sha256(crlf(text)).hexdigest()!=INPUT_HASH:
        raise ValueError('Unexpected input. Check action boundaries against the approved source.')
    return patch(text)

def align(text, delta):
    # Only change PAD action indentation. A PS here-string terminator must start at column one.
    spans = iter(literals(text))
    end = 0
    span = next(spans,None)
    out = []
    for line in text.splitlines(keepends=True):
        while span and end>=span[1]:
            span = next(spans,None)
        if not span or end<=span[0]:
            if delta<0 and not line.startswith(' '*(-delta)):
                raise ValueError('Invalid dedent: '+line[:50])
            out.append(' '*delta+line[max(0,-delta):])
        else:
            out.append(line)
        end+=len(line)
    return ''.join(out)

def prepare(name,body):
    return '\n'.join([
        'IF SixMode = '+literal('CheckPages')+' THEN',
        '    SET PageReceipt TO '+literal(STAMP+'-'+name),
        'ELSE',align(body,4),'END'])

def branch(phase,yes,no):
    return '\n'.join(['IF SixMode = '+literal(phase)+' THEN',align(yes,4),'ELSE',align(no,4),'END'])

def guard(message):
    return 'EXIT Code: 1 ErrorMessage: '+literal(message)

def split_pages(source):
    lines=source.splitlines()
    def grab(i,j):
        return '\n'.join(lines[i-1:j])
    footer=source[source.index(FOOTER):]
    def page(body):
        return body.rstrip()+'\n\n'+footer
    # One shared stage action instead of repeating identical PowerShell 26 times.
    for i in range(26):
        assert grab(53+i*33,83+i*33)==grab(53,83)
    setup=branch('Inspect',grab(1,48),
        branch('Stage',align(grab(53,83),-4),
        branch('Finish',align(grab(909,985),-4),
               guard('Start from Main. RuntimeSetup needs a valid preparation step.'))))
    pages={'RuntimeSetup':page(prepare('RuntimeSetup',setup))}
    idx=0
    for name,first,last,count in WORK:
        stage=[]
        for unused in range(count):
            # Base64 boundaries align because 5400 is a multiple of three.
            # Global BundlePart can span two subflows. Cap the script at 3 parts.
            offset,part=align(grab(51+idx*33,52+idx*33),-4).splitlines()
            if idx%3==0:
                stage.extend([offset,part])
            else:
                stage.append(part.replace("TO $"+3*chr(39),"TO $"+3*chr(39)+"%BundlePart%"))
            if idx%3==2 or idx==25:
                stage.append('CALL RuntimeSetup')
            idx+=1
        run=align(grab(first,last),-len(re.match(' *',lines[first-1])[0]))
        pages[name]=page(prepare(name,branch('Stage','\n'.join(stage),
                    branch('Run',run,guard('Start this automation from Main.')))))
    assert idx==26
    main=['SET ProgressText TO '+literal('Checking all five global subflows'),
          'SET SixMode TO '+literal('CheckPages')]
    for name in NAMES[:-1]:
        main+=['SET PageReceipt TO '+literal(''),'CALL '+name,
               'IF PageReceipt <> '+literal(STAMP+'-'+name)+' THEN',
               '    '+guard('Check '+name+'. Paste the complete matching page into the global subflow.'),'END']
    main+=['SET ProgressText TO '+literal('Checking embedded runtime files'),
           'SET SixMode TO '+literal('Inspect'),'CALL RuntimeSetup',grab(49,50),
           '    SET SixMode TO '+literal('Stage')]
    for name,_,_,_ in WORK:
        main+=['    SET ProgressText TO '+literal('Preparing embedded files from '+name),'    CALL '+name]
    main+=['    SET SixMode TO '+literal('Finish'),'    CALL RuntimeSetup',grab(986,989),
           'SET SixMode TO '+literal('Run'),'SET ProgressText TO '+literal('Opening the local workbook selector'),
           'CALL WorkbookReader',grab(1004,1018),'    CALL LibraryLookupEngine','    CALL ReportEngine',
           grab(1234,1234),'        CALL DispatchRequest',grab(1301,1316)]
    pages['Main']=page('\n'.join(main))
    return pages

def build(source_path=BASE):
    pages=split_pages(readbase(source_path))
    dest=ROOT/'pages'
    dest.mkdir(exist_ok=True)
    checks=[]
    for name in NAMES:
        text=pages[name]
        data=crlf(text)
        if len(data)>60000: raise ValueError('Oversize paste page: '+name)
        (dest/(name+'.txt')).write_bytes(data)
        checks.append(sha256(data).hexdigest()+'  pages/'+name+'.txt')
        print(name,len(data),'bytes,',len(mask(text).strip().splitlines()),'action lines')
    (ROOT/'SHA256SUMS').write_text('\n'.join(checks)+'\n')

if __name__=='__main__':build(*sys.argv[1:])
