# Use an independent reader to drive the actual planner with the small XLSX examples.
from pathlib import Path
import json,subprocess,zipfile
from xml.etree import ElementTree as ET
root=Path(__file__).resolve().parents[1]
books=[]
for n in ['01_Create.xlsx','02_Update.xlsx']:
 with zipfile.ZipFile(root/'samples'/n) as z:
  assert z.testzip() is None
  sheet=ET.fromstring(z.read('xl/workbook.xml')).find('.//{*}sheet').get('name')
  rows=ET.fromstring(z.read('xl/worksheets/sheet1.xml')).findall('.//{*}row')
  books.append([sheet,*[[c.find('.//{*}t').text for c in r.findall('{*}c')] for r in rows]])
assert len(books[0])==len(books[1])==3 and books[0][1]==books[1][1]
assert [i for i,(a,b) in enumerate(zip(books[0][2],books[1][2])) if a!=b]==[1]
subprocess.run(['node','tests/samples.cjs'],cwd=root,input=json.dumps(books),text=True,check=True)
