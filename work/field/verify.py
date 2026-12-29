"""Repeat held-out positioning trials. Timing does not affect replay equality."""
from bench import *
from hashlib import sha256
def digest(f): return sha256(f.read_bytes()).hexdigest()
def signature():
    files=[*sorted((ROOT/'godot/sim').glob('*.gd')),*sorted((ROOT/'godot/assets').glob('*.json')),
           *sorted((ROOT/'godot/assets/winter').glob('*/map.json')),
           *[ROOT/'godot/tests'/name for name in ('field_match.gd','field_arena.gd','economy_arena.gd')]]
    return sha256(''.join(digest(f) for f in files).encode()).hexdigest()
def repeat(item):
    name,index=item
    base=HERE/'reserved'/name
    src=read(base/str(index)/'in.json')
    if src.get('model'): src['model']=(ROOT/'godot/assets/siting_trial.json').as_posix()
    actual=worker('recheck/'+name,index,src,'field_match' if name=='duel' else 'field_arena')
    expected=read(base/'report.json')['rows'][index]
    for row in [actual,expected]: row.pop('us',None)
    if actual!=expected: raise ValueError((name,index,actual,expected))
    return True
if __name__=='__main__':
    assert digest(HERE/'reserved/siting.json')==digest(ROOT/'godot/assets/siting_trial.json')
    jobs=[(name,j) for name in ('fixed','duel') for j in range(len(read(HERE/'reserved'/name/'report.json')['rows']))]
    if not jobs: raise ValueError('no archived games')
    before=signature()
    with cf.ThreadPoolExecutor(max_workers=8) as pool:
        n=sum(pool.map(repeat,jobs))
    if before!=signature(): raise RuntimeError('simulation changed during replay')
    write(HERE/'verified.json',dict(signature=before,replayed=n,trial=digest(ROOT/'godot/assets/siting_trial.json')))
    print('replay matched',n)
