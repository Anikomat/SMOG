"""Audit the actual archived release, separate from the source directory."""
import pathlib,struct,hashlib,json,sys,collections,re,zipfile
here=pathlib.Path(__file__).resolve().parent
manifest=json.loads((here/'manifest.json').read_bytes())
src=pathlib.Path(sys.argv[1])
accelerated=(here/'stage/native/smog.gdextension').is_file()
if accelerated:
    library=(here/'stage/native/smog.dll').read_bytes()
    assert library[:2]==b'MZ' and (here/'dist/smog.dll').read_bytes()==library
if src.suffix=='.zip':
    with zipfile.ZipFile(src) as z:
        names=['Play.exe','LICENSE','licenses/attributions.json','licenses/godot/LICENSE.txt','licenses/godot/COPYRIGHT.txt']
        if accelerated:
            names.insert(1,'smog.dll')
            assert z.read('smog.dll')==library
        assert z.namelist() in (names,names+['VERSION.txt'])
        assert z.testzip()==None
        print('ZIP',z.namelist(),src.stat().st_size)
        assert hashlib.sha256(z.read('Play.exe')).digest()==hashlib.sha256((here/'dist/Play.exe').read_bytes()).digest()
    src=here/'dist/Play.exe'
f=src.open("rb")
start=0
if src.suffix=='.exe':
    f.seek(-12,2)
    size,end=struct.unpack('<Q4s',f.read(12))
    assert end==b'GDPC',(size,end)
    start=f.tell()-12-size
    f.seek(start)
    print('EXE',src.stat().st_size,'PCK begins',start)
m,v,ma,mi,pt,flags,base,table=struct.unpack('<4sIIIIIQQ',f.read(40))
assert (m,v,ma,mi,pt)==(b'GDPC',3,4,5,1)
if flags&2: base+=start
f.seek(table+start)
def dword():return struct.unpack('<I',f.read(4))[0]
entries={}
for i in range(dword()):
    name=f.read(dword()).decode().strip('\x00')
    offset,size,md5,kind=struct.unpack('<QQ16sI',f.read(36))
    assert name not in entries and not name.startswith('/') and '..' not in name.split('/'),name
    entries[name]=(offset+base,size,md5)
print('pack',len(entries),'entries',dict(collections.Counter(pathlib.PurePosixPath(k).suffix for k in entries)))
for name in entries:
    assert not re.search(r'(^|/)(tests?|docs?|work|outputs|[_.]?git|design|training|checkpoints?|editor|slides?|screenshots?|drafts?)(/|$)|\.(gd|cs|py|cjs|js|html|md|pdf|docx?|potx|odt|txt|ps1|bat|cmd|log|xlsx?|tscn|bak)$|README|[a-zA-Z]:[/\\]',name,re.I), name
    assert name.startswith(('sim/','view/','assets/','.godot/')) or name in ['project.binary','main.tscn.remap'] or (accelerated and name=='native/smog.gdextension'),name
if accelerated:
    assert 'native/smog.gdextension' in entries and '.godot/extension_list.cfg' in entries
# All three eras and aircraft share the same two native-size sheets.
for atlas in ('unit_focus','unit_cards','nato_cards','air_wings'):
    assert sum('/'+atlas+'.png-' in k and k.endswith('.ctex') for k in entries)==1,atlas
assert not any(re.search(r'/(?:portraits|chips|air_cards|air_chips|era_cards|era_chips|cards)\.png',k) for k in entries)
assert not any(k.endswith(('.safetensors','.psd','.pt','.onnx')) for k in entries)
verified=0
samples=set()
for name,(start,size,digest) in entries.items():
    f.seek(start)
    data=f.read(size)
    assert hashlib.md5(data).digest()==digest,name
    if name=='native/smog.gdextension': assert b'smog.dll' in data
    if name.endswith('.sample'):
        wav='assets/combat/'+pathlib.PurePosixPath(name).name.split('.wav-')[0]+'.wav'
        assert wav in manifest and wav not in samples and wav+'.import' in entries, name
        assert (here/'stage'/name).read_bytes()==data, name
        samples.add(wav)
    if name=='.godot/extension_list.cfg' and accelerated: assert b'res://native/smog.gdextension' in data
    if name.endswith('.ctex'):
        # A clean runner imports only stage/. Match the import receipt to the
        # tracked PNG and the packed texture without a developer editor cache.
        imported=here/'stage'/name
        png=pathlib.Path('assets')/(imported.name.split('.png-')[0]+'.png')
        original=(here.parents[1]/'godot'/png).read_bytes()
        assert hashlib.sha256(original).hexdigest()==manifest[png.as_posix()],name
        assert original==(here/'stage'/png).read_bytes(),name
        receipt=imported.with_suffix('.md5').read_text(encoding='utf8')
        assert f'source_md5="{hashlib.md5(original).hexdigest()}"' in receipt,name
        assert f'dest_md5="{digest.hex()}"' in receipt,name
        assert data==imported.read_bytes(),name
        print('Verified native texture',name,hashlib.sha256(data).hexdigest())
    if name.endswith(('.json','.bin','.png')) and name.startswith('assets/'):
        assert hashlib.sha256(data).hexdigest()==manifest[name],name
        verified+=1
    if not name.endswith(('.ctex','.png','.fontdata')):
        for private in [b'Aniko',b'codex-runtimes',b'work/migration',b'Documents/Codex',b'\\Users\\',b'C:/Users/',b'work/delivery',b'res://tests/']:
            assert private not in data,(name,private)
assert samples=={k for k in manifest if k.endswith('.wav')} and samples
print(len(samples),'combat samples verified')
for name,digest in manifest.items():
    if (name.endswith(('.json','.bin')) or (name.endswith('.png') and name.count('/')>=2)):
        assert name in entries,name
    if name.endswith('.gd'):assert name+'c' in entries,name
print(verified,'runtime data verified. No project, documents, training, tests or absolute developer paths.')
print('SHA256:',hashlib.sha256(src.read_bytes()).hexdigest())
