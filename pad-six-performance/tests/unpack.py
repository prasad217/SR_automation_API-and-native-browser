"""Recover the exact installed files from a checkout of the six released pages."""
from pathlib import Path
import sys,re,io,base64,zipfile,hashlib
root=Path(__file__).resolve().parent.parent
dest=root/'scratch'/'SR_Universal'/'Runtime'/'v1.4.6-api4.4'
def extract():
    dest.mkdir(parents=True,exist_ok=True)
    bundle=bytearray()
    for page in ('WorkbookReader','LibraryLookupEngine','DispatchRequest','ReportEngine'):
        data=(root/'pages'/(page+'.txt')).read_text()
        for line in data.splitlines():
            if line.strip().startswith('SET BundleOffset TO '):
                assert int(line.split()[-1])==len(bundle)
            if line.strip().startswith('SET BundlePart TO '):
                part=line.split(chr(39)*3)[1].removeprefix('%BundlePart%')
                bundle+=base64.b64decode(part,validate=True)
    setup=(root/'pages'/'RuntimeSetup.txt').read_text()
    assert hashlib.sha256(bundle).hexdigest() in setup
    with zipfile.ZipFile(io.BytesIO(bundle)) as z:
        assert len(z.namelist())==14
        for n in z.namelist():
            assert Path(n).name==n and re.fullmatch(r'[A-Za-z0-9_-]+\.(js|ps1|html)',n)
            b=z.read(n)
            assert hashlib.sha256(b).hexdigest() in setup
            (dest/n).write_bytes(b)
if __name__=='__main__':
    extract()
    if len(sys.argv)>1:
        qa=Path(sys.argv[1]).resolve()
        assert qa.name=='qa' and qa.parent==root
        for n in ('windows.ps1','dashboard.html','operation-selector.html','LibraryLookupEngine.js','DispatchRequest.js'):
            (qa/'runtime'/n).write_bytes((dest/n).read_bytes())
        for n in ('windows.ps1','dashboard.html','operation-selector.html'):
            (qa/'src'/n).write_bytes((dest/n).read_bytes())
        # The project tests check the planner and public adapter separately.
        whole=(dest/'windows.ps1').read_text()
        (qa/'src'/'windows.ps1').write_text(whole[:whole.index('# Public API adapter for the existing PAD')])
        (qa/'src'/'public-bootstrap.ps1').write_text(whole[whole.index('function Get-SRPublicTargetUrl'):])
        js=(dest/'LibraryLookupEngine.js').read_text()
        (qa/'src'/'universal.js').write_text(js[js.index('/* SR Universal runtime'):js.index('/* Small PAD packets')])
        (qa/'src'/'runtime-bridge.js').write_text(js[js.index('/* Small PAD packets'):js.index('window.__SRBuild=')])
