# Render real screenshots using the saved, pre-pixel view in an isolated local game.
from pathlib import Path
from shutil import copy2,copytree
import zipfile,os
data=Path(__file__).resolve().parent
current=data.parents[1]/"godot"
older=data/'old_view'/'godot'
older.mkdir(exist_ok=True,parents=True)
for name in ['project.godot','main.tscn']:
    copy2(current/name,older/name)
for item in ['sim','.godot']:
    copytree(current/item,older/item,dirs_exist_ok=True)
def link(a,b):
    if not Path(b).is_file():os.link(a,b)
copytree(current/'assets',older/'assets',copy_function=link,dirs_exist_ok=True)
with zipfile.ZipFile(data/'before-pixels.zip')as archive:
    for entry in archive.namelist():
        if not entry.startswith('godot/view/') or '..' in Path(entry).parts:continue
        archive.extract(entry,older.parent)
(older/'tests').mkdir(exist_ok=True)
s=(current/'tests'/'clarity.gd').read_text('utf-8')
s=s[:s.index('func sweep')] +s[s.index('func run'):]
s=s.replace('if "--sweep" in args: await sweep(anchor)','').replace('res://../work/combined','res://../captures')
s=s.replace('check(f.visible_count>=4,"visible at "+str(z))','pass # Measure old drawing distance without assuming the new cutoffs.')
(older/'tests'/'clarity.gd').write_text(s,encoding='utf-8')
print('Baseline Godot view scripts',len(list((older/'view').rglob('*.gd'))))
