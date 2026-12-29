"""Keep deterministic comparisons separate from subsequent engineering work."""
from lab import *
import shutil

def freeze(tag):
    folder=HERE/'checkpoints'/tag
    if folder.exists(): raise ValueError('name already taken')
    base=ROOT/'godot'
    for pattern in ('sim/*.gd','tests/*.gd','assets/*.json','assets/winter/*/map.json'):
        for f in base.glob(pattern):
            to=folder/f.relative_to(base)
            to.parent.mkdir(exist_ok=True,parents=True)
            shutil.copyfile(f,to)
    if not (folder/'assets/approach.json').exists() and (HERE/'forecast.json').exists():
        shutil.copyfile(HERE/'forecast.json',folder/'assets/approach.json')
    (folder/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Approach lab"\n','utf-8')
    print(folder)

if __name__=='__main__': freeze(sys.argv[1])
