"""Repeat archived match inputs with the actual default controller through victory."""
from verify import *
from duel import evaluate

def repeat():
    assert not os.environ.get('HEGU_SNAPSHOT'), 'Full checks must use the installed project'
    version=signature()
    records=[]
    sets={}
    for tag in ['final16','new16','long6']:
        expected=verify_source(tag)
        jobs=[]
        for i in range(len(expected)):
            src=read(HERE/'runs'/tag/str(i)/'input.json')
            src.update(variant='active')
            src.pop('model_path',None)
            jobs.append(src)
        rows=batch('replay/complete/'+tag,jobs,'approach_match',int(os.getenv('HEGU_JOBS','8')))
        assert version==signature()
        assert all(r['winner'] in [0,1] and r['minCash']>=0 and all(s['ledger']<=.01 for s in r['stats']) for r in rows)
        diffs={str(i):compare(r,expected[i]) for i,r in enumerate(rows) if expected[i]!=r}
        stats,pairs=evaluate(rows)
        result=HERE/'replay/complete'/tag/'report.json'
        write(result,dict(variant='active',control='reference',stats=stats,pairs=pairs,rows=rows))
        sets[tag]=dict(archive=sha(HERE/'runs'/tag/'report.json'),live=sha(result),differences=diffs,count=len(rows))
        records+=rows
        print(tag,'victories',stats['wins'],'of',len(rows),'discrepancies',len(diffs),str(diffs)[:160],flush=True)
    stats,pairs=evaluate(records)
    write(HERE/'complete.json',dict(signature=version,sets=sets,stats=stats,pairs=pairs,
        ticks=sum(r['tick'] for r in records),model=sha(ROOT/'godot/assets/approach.json')))
    print('Completed',stats['complete'],'runs, wins',stats['wins'],'margin',stats['vp'],flush=True)
    assert not any(item['differences'] for item in sets.values()),'Review replay/complete/*/report.json before reporting'

if __name__=='__main__': repeat()
