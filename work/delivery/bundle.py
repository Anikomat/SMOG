"""One runnable Windows executable. Validate before moving into the delivery folder."""
from pathlib import Path
import subprocess,sys,zipfile,hashlib,os
b=Path(__file__).resolve().parent
p=b/'dist/Play.exe'
z=b/'Windows-x64.zip'
deliver=b.parents[1]/'outputs'/'试玩包'/'Windows-x64.zip'
assert not deliver.exists() or deliver.read_bytes()==z.read_bytes()
subprocess.run([sys.executable,str(b/'audit.py'),str(p)],check=True)
with zipfile.ZipFile(z,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=6) as pack:
    pack.write(p,'Play.exe')
subprocess.run([sys.executable,str(b/'audit.py'),str(z)],check=True)
if '--publish' in sys.argv:
    deliver.parent.mkdir(parents=True,exist_ok=True)
    assert not deliver.exists()
    z.rename(deliver)
    z=deliver
print('ZIP',z.stat().st_size,'bytes',round(z.stat().st_size/1048576,1),'MiB')
print('ZIP SHA256',hashlib.sha256(z.read_bytes()).hexdigest())
