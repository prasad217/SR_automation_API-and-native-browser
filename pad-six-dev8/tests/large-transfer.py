"""Exercise real workbook input, handler and gzip return over local Windows transports."""
import base64, os, tempfile, zipfile, subprocess, random
from pathlib import Path
root=Path(__file__).resolve().parents[1]
rng=random.Random(814)
with tempfile.TemporaryDirectory() as td:
    book=Path(td)/'wide.xlsx'
    with zipfile.ZipFile(root/'samples/01_Create.xlsx') as src,zipfile.ZipFile(book,'w',zipfile.ZIP_DEFLATED) as dst:
        for name in src.namelist():
            data=src.read(name)
            if name=='xl/worksheets/sheet1.xml':
                cells=[]
                for i in range(130):
                    col=chr(65+i//26)+chr(65+i%26)
                    value=base64.b64encode(rng.randbytes(18000)).decode()
                    cells.append(f'<c r="{col}1" t="inlineStr"><is><t>{value}</t></is></c>')
                data=data.replace(b'E2"/>',b'EZ2"/>').replace(b'</row>', ''.join(cells).encode()+b'</row>',1)
            dst.writestr(name,data)
    for resident in [True,False]:
        env=dict(os.environ,SR_STRESS_BOOK=str(book),SR_TEST_WORKER=str(int(resident)),SR_DISABLE_WORKER=str(int(not resident)))
        print('worker' if resident else 'standalone',flush=True)
        subprocess.run(['node','tests/host4.cjs'],env=env,cwd=root,check=True,timeout=180)
