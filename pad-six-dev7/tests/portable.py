"""Synthetic credential-store fixture for the two Windows-only mock journeys.
Only a temporary copy is compiled. All remote transport is replaced by the test server.
"""
import os,tempfile,shutil,subprocess,sys
from pathlib import Path
root=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as temp:
 folder=Path(temp)
 for d in ['build','src','tests','samples']:
  shutil.copytree(root/d,folder/d)
 src=folder/'src/windows.ps1'
 with src.open('a',encoding='utf-8') as f:
  f.write("""
# Test-only mock. No credentials are persisted.
function Save-SRPublicCredential($Frame,$Credential){
 if($Frame.settings.tenantId -cne 'demo123' -or !$Credential.secret.StartsWith('fictional-key-for-test')){throw 'Unexpected fixture'}
 $global:testKey=$Credential
}
function Read-SRPublicCredential($Frame){
 if($Frame.settings.tenantId -cne 'demo123'){throw 'Unexpected fixture'}
 return $global:testKey
}
""")
 subprocess.run([sys.executable,'build/build.py'],cwd=folder,check=True,stdout=subprocess.DEVNULL)
 subprocess.run(['node','tests/roundtrip.cjs','access_groups','communication_templates'],cwd=folder,check=True,env=dict(os.environ,SR_DISABLE_WORKER='1',SR_TEST_PWSH=os.environ.get('SR_TEST_PWSH','pwsh')))
