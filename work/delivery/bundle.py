"""Validate the Windows executable and optional simulation library before delivery."""
from pathlib import Path
import subprocess,sys,zipfile,hashlib,os
b=Path(__file__).resolve().parent
p=b/'dist/Play.exe'
root=b.parents[1]
ci='--ci' in sys.argv
accelerated=(b/'stage/native/smog.gdextension').is_file()
assert not ci or accelerated, 'Missing Windows simulation accelerator'
z=b/'release/SMOG-Windows-x64.zip' if ci else b/'Windows-x64.zip'
z.parent.mkdir(exist_ok=True)
deliver=b.parents[1]/'outputs'/'试玩包'/'Windows-x64.zip'
assert ci or not deliver.exists() or deliver.read_bytes()==z.read_bytes()
subprocess.run([sys.executable,str(b/'audit.py'),str(p)],check=True)
with zipfile.ZipFile(z,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=6) as pack:
    pack.write(p,'Play.exe')
    if accelerated:
        pack.write(b/'dist/smog.dll','smog.dll')
    pack.write(root/'LICENSE','LICENSE')
    pack.write(b/'stage/assets/attributions.bin','licenses/attributions.json')
    for notice in ('LICENSE.txt','COPYRIGHT.txt'):
        pack.write(root/'third_party/godot'/notice,'licenses/godot/'+notice)
    if ci:
        pack.writestr('VERSION.txt',os.environ['GITHUB_REF_NAME']+'\n'+os.environ['GITHUB_SHA']+'\n')
subprocess.run([sys.executable,str(b/'audit.py'),str(z)],check=True)
if '--publish' in sys.argv:
    deliver.parent.mkdir(parents=True,exist_ok=True)
    assert not deliver.exists()
    z.rename(deliver)
    z=deliver
print('ZIP',z.stat().st_size,'bytes',round(z.stat().st_size/1048576,1),'MiB')
digest=hashlib.sha256(z.read_bytes()).hexdigest()
print('ZIP SHA256',digest)
if ci:
    (z.parent/'SHA256SUMS.txt').write_text(f'{digest}  {z.name}\n', encoding='ascii')
