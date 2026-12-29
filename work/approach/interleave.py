"""Co-schedule archived, pre-optimization and installed code. No renderer."""
from verify import *
import shutil

def trial():
    version=signature()
    root=HERE/'interleaved'
    root.mkdir(exist_ok=True)
    for source,name in [(HERE/'reference','old'),(HERE/'checkpoints/v12','first'),(ROOT/'godot','')]:
        target=root/name/'sim'
        target.mkdir(parents=True,exist_ok=True)
        for src in (source/'sim').glob('*.gd'):
            code=src.read_text('utf-8')
            if name: code=code.replace('res://sim/',f'res://{name}/sim/')
            (target/src.name).write_text(code,encoding='utf-8')
    assets=root/'assets'
    assets.mkdir(exist_ok=True)
    for src in (ROOT/'godot/assets').glob('*.json'): shutil.copyfile(src,assets/src.name)
    shutil.copyfile(HERE/'interleave.gd',root/'interleave.gd')
    (root/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Interleaved pressure"\n',encoding='utf-8')
    target=HERE/'interleaved.json'
    log=HERE/'interleaved.log'
    result=subprocess.run([str(GODOT),'--headless','--path',str(root),'--script','interleave.gd','--quit-after','2','--log-file',str(log),'--',target.as_posix()],
        env=dict(os.environ,APPDATA=str(root)),stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=250,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
    print(result.stdout.decode(errors='replace')[:1500])
    assert b'ERROR:' not in result.stdout and not result.returncode
    report=read(target)
    assert version==signature() and not report['errors']
    report['signature']=version
    write(target,report)
if __name__=='__main__': trial()
