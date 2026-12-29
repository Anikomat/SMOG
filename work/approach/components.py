"""Leave out one controller per paired scene. All trials use installed assets."""
from verify import *
from report import detail
import random
TAGS=dict(old={'variant':'base'},all={'variant':'active'},
        no_bend={'variant':'active','minus':'enabled'},no_relay={'variant':'active','minus':'relay'},
        no_escort={'variant':'active','minus':'escort'},no_edge={'variant':'active','minus':'secure'},
        bend_only={'variant':'route'},relay_only={'variant':'relay'})
KEYS=['moving_with_fire_pct','stationary_fire_pct','member_cover_pct','walking_cover','uncovered','moving_bare','first_cap','loss','bends','screens','shifted']
def experiment():
    version=signature()
    assert not os.getenv('HEGU_SNAPSHOT')
    reference=verify_source('oldFinal')
    live=verify_source('newFinal')
    out={}
    rng=random.Random(61734)
    for label,switches in TAGS.items():
        jobs=[dict(read(HERE/'runs/newFinal'/str(i)/'input.json'),**switches) for i in range(len(live))]
        rows=batch('components/'+label,jobs,'approach_components',int(os.getenv('HEGU_JOBS','6')))
        assert version==signature()
        for i,r in enumerate(rows):
            assert (r['seed'],r['map'])==(live[i]['seed'],live[i]['map']) and r['ticks']==1200
            if label in ('all','old'):
                diff=compare(r,(reference if label=='old' else live)[i])
                assert not diff,(label,i,diff)
            assert sum(q[0] for q in r['roles'])==r['motion']
            assert abs(100*sum(q[2] for q in r['roles'])/r['motion']-r['uncovered'])<.0001
        stats={k:round(mean(r[k] for r in rows),4) for k in KEYS}
        roles=[]
        for j in range(4):
            q=[sum(r['roles'][j][k] for r in rows) for k in range(6)]
            roles.append(dict(moving=q[0],seen=q[1],open=q[2],not_firing=q[3],
                member_steps=q[4],unsheltered_seen_group=q[5],rate=100*q[2]/max(q[0],1),per_match=q[2]*.2/len(rows)))
        delta=detail(list(zip(rows,live)),rng)
        write(HERE/'components'/label/'report.json',dict(variant=switches,stats=stats,roles=roles,rows=rows))
        out[label]=dict(params=switches,stats=stats,roles=roles,live_minus=delta,count=len(rows))
        print(label,*[stats[k] for k in KEYS[:7]],flush=True)
    write(HERE/'components.json',dict(signature=version,model=sha(ROOT/'godot/assets/approach.json'),groups=out))
if __name__=='__main__': experiment()
