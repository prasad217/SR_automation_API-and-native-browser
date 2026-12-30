import base64,io,zipfile,re,pathlib,hashlib
P=pathlib.Path
s=P('../MAIN_EMBEDDED.txt').read_text()
pat=r"SET BundlePart TO \$'''([a-zA-Z0-9+/=]+)'''"
parts=re.findall(pat,s)
data=b''.join(map(base64.b64decode,parts))
h=lambda x:hashlib.sha256(x).hexdigest()
z=zipfile.ZipFile(io.BytesIO(data))
files={n:z.read(n) for n in z.namelist()}
assert all(h(x) in s for x in files.values())
if __name__=='__main__':
 print(len(parts),len(parts[0]),len(data),h(data),s.count(h(data)))
 P('old').mkdir(exist_ok=True)
 for n,x in files.items():P('old',n).write_bytes(x)
