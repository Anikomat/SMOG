"""Create a disposable, allow-listed release project. The playable project stays untouched."""
from pathlib import Path
import json, re, shutil, hashlib, sys
B=Path(__file__).resolve().parent
root=B.parents[1]
G=root/'godot'
A=G/'assets'
S=B/'stage'
out=S/'assets'
for path in (S,out,B/'profile',B/'local',B/'dist'):
    path.mkdir(exist_ok=True)
files={}
presets=json.loads((A/'battlefields.json').read_text(encoding='utf8'))
images=','.join('assets/'+(m['folder']+'/' if m['folder'] else '')+'lod/*.png' for m in presets)
def write(dest,data):
    if isinstance(data,str): data=data.encode('utf8')
    files[dest.relative_to(S).as_posix()]=hashlib.sha256(data).hexdigest()
    dest.parent.mkdir(parents=True,exist_ok=True)
    if not dest.is_file() or dest.read_bytes()!=data: dest.write_bytes(data)
def copy(f):
    write(S/f.relative_to(G),f.read_bytes())
def read(f):return f.read_text(encoding='utf-8-sig')
copy(G/'main.tscn')
copy(G/'view/briefing/menu.tscn')
copy(A/'briefing.bin')
# Native outputs are local build products. CI cross-compiles fresh binaries
# into the staged project after this step. Never ship the host library.
native=G/'native'
if sys.platform=='win32' and (native/'smog.gdextension').is_file():
    copy(native/'smog.gdextension')
    copy(native/'smog.dll')
else:
    for name in ('smog.gdextension','smog.dll','libsmog.so'):
        (S/'native'/name).unlink(missing_ok=True)
ini=read(G/'project.godot').replace('"GL Compatibility"','"Mobile"').replace('="gl_compatibility"','="mobile"')
ini+='\nrendering_device/fallback_to_opengl3=true\n'
write(S/'project.godot',ini)
template=(B/'windows_release_x86_64.exe').as_posix()
debug=(B/'windows_debug_x86_64.exe').as_posix()
write(S/'export_presets.cfg',f'''[preset.0]
name="Windows"
platform="Windows Desktop"
runnable=true
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter="*.json,*.bin,{images}"
exclude_filter=""
export_path="../dist/Play.exe"
encryption_include_filters=""
encryption_exclude_filters=""
encrypt_pck=false
encrypt_directory=false
script_export_mode=2

[preset.0.options]
custom_template/debug="{debug}"
custom_template/release="{template}"
debug/export_console_wrapper=0
binary_format/embed_pck=true
binary_format/architecture="x86_64"
codesign/enable=false
application/modify_resources=false
application/export_angle=2
application/export_d3d12=2
texture_format/bptc=true
texture_format/s3tc=true
texture_format/etc2_astc=false
ssh_remote_deploy/enabled=false
''')
preloaded=set()
runtime_data=set()
for tree in ['sim','view']:
    for f in (G/tree).rglob('*'):
        if f.suffix=='.gd':
            text=read(f)
            # Image.load_from_file and FileAccess read pack paths directly. Never resolve
            # baked map resources as external, editable files next to the exe.
            text=re.sub(r'ProjectSettings\.globalize_path\(([^()\n]+)\)',r'\1',text)
            if f.name=='main.gd':
                text=text.replace('自定义地图由本机 Node 与 Edge 离线生成。','自定义地图由本机浏览器离线生成。')
                text=text.replace('var three:="--world3d" in OS.get_cmdline_user_args() or (world_3d and "--world2d" not in OS.get_cmdline_user_args())','var three:=world_3d')
                first=text.index('\tvar node := OS.get_environment("SMOG_NODE")')
                last=text.index('func next_map_path()',first)
                end=text.index('func generate_map(',last)
                text=text[:end]+text[text.index('func check_generation():',end):]
                text=text[:first]+read(B/'portable.inc')+'\n\n'+text[last:]
            if f.name=='field.gd':
                text=text.replace('spatial_requested="--world3d" in args or (world_3d and "--world2d" not in args)','spatial_requested=world_3d')
            assert 'codex-runtimes' not in text and 'ProjectSettings.globalize_path(' not in text, f
            preloaded.update(re.findall(r"""preload\(\s*['"]res://(assets/[^'"]+)['"]\s*\)""",text))
            runtime_data.update(re.findall(r"""['"]res://assets/([^/'"]+\.json)['"]""",text))
            write(S/f.relative_to(G),text)
        elif f.suffix in {'.gdshader','.gdshaderinc','.uid'}:
            copy(f)
for name in ('unit_focus.png','unit_cards.png','nato_cards.png','field.fnt','glyphs.png','air_wings.png','briefing.fnt','briefing_type.png'):
    copy(A/name)
    copy(A/(name+'.import'))
# Ship only samples and top-level data referenced by the game. Map-specific
# data and dynamic filenames are handled by the preset loop below.
for rel in sorted(preloaded):
    if not rel.startswith('assets/combat/') or not rel.endswith('.wav'): continue
    f=G/rel
    copy(f)
    copy(f.with_name(f.name+'.import'))
for name in sorted(runtime_data): copy(A/name)
for f in (A/'relief').glob('geometry.*'): copy(f)
# Raw unwarped streamed world textures. Keep the same bytes and Godot file API.
def raw(f):
    copy(f)
    if f.suffix=='.png': write(S/f.relative_to(G).with_name(f.name+'.import'),'[remap]\n\nimporter="keep"\n')
raw(A/'lod/clouds.png')
for image in sorted((A/'lod').glob('grain_*.png')): raw(image)
for item in presets:
    name=item['folder']
    folder=A/name
    if name:
        copy(folder/'map.json')
        if (folder/'environment.json').exists(): copy(folder/'environment.json')
    lod=folder/'lod'
    for image in ('height','horizon','illumination','top'):
        raw(lod/(image+'.png'))
    copy(lod/'levels.json')
    if not name:copy(lod/'landscape.json')
    soil=lod/'surface3d'
    copy(soil/'layout.json')
    raw(soil/'region.png')
    n=json.loads(read(soil/'layout.json'))['count']
    for y in range(n):
        for x in range(n):raw(soil/('page_%d_%d.png'%(x,y)))
missing=sorted(preloaded-files.keys())
if missing:
    raise FileNotFoundError(f"Missing preloaded game assets in manifest: {missing}")
# Carry dependency attributions inside the game data. No sidecar documents.
notices={}
for f in sorted([*A.glob('*.txt'),*(A/'LICENSES').rglob('*.txt'),*(G/'view').rglob('LICENSE.txt')]):
    notices[f.parent.name if f.parent!=A else 'Fusion Pixel']=read(f)
write(out/'attributions.bin',json.dumps(notices,ensure_ascii=False))
write(out/'cartography.bin',(B/'cartography.bin').read_bytes())
(B/'manifest.json').write_text(json.dumps(files,ensure_ascii=False,indent=2),encoding='utf-8')
print(len(files),'staged files.',round(sum((S/f).stat().st_size for f in files)/1048576,2),'MiB')
