"""Compare an optimized simulation to the original under concentrated contact."""
from profile_sim import *
import numpy as np
from statistics import median
TESTNAME='tracked_contact'
GD='''extends SceneTree
const Battle=preload("res://sim/battle.gd")
var out:=[]
func _init():
	var args:=OS.get_cmdline_user_args()
	bench(int(args[1]),int(args[2]))
	var file:=FileAccess.open(args[0],FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	quit()

func bench(count:int,length:int):
%SETUP%
	var plans:=0
	for i in length:
		var start:=Time.get_ticks_usec()
		var slots=b.tactics.positions.calls[0]+b.tactics.positions.calls[1]
		var requests=b.tactics.calls[0]
		b.step()
		var dt:=Time.get_ticks_usec()-start
		var snapshot:=Time.get_ticks_usec()
		session._snapshot(true)
		var build:=Time.get_ticks_usec()-snapshot
		var digest:=PackedInt32Array()
		for u in b.living:
			digest.append(hash([u.id,u.pos,u.hp,u.heading,u.gun_yaw,u.next_plan,u.route,u.waypoint,u.leg,
				u.state,u.people.pos,u.people.health,u.ammo,u.at_rounds,u.cooldown,u.seen,u.fire_window,
				u.sight_id,u.sight_tick,u.sight_slot,u.fire_site.point if u.fire_site else Vector2.INF]))
		var p=b.tactics.positions
		var n=b.tactics.calls[0]-requests
		plans+=n
		out.append([i+1,dt,build,b.timings[1],b.timings[2],n,p.calls[0]+p.calls[1]-slots,b.weapons.tested,b.weapons.fired,b.living.size(),hash(digest)])
	print("END ",plans," plans ",b.weapons.fired," volleys ",b.living.size()," alive")
'''
def measure(root,tag,n,steps=40,more=None):
    script=(root/'tests/suite.gd').read_text('utf8')
    setup=script.split('func bench(count: int):\n')[1].split('var samples :=')[0].rstrip()
    dest=root/'tests'/(TESTNAME+'.gd')
    assert root != GAME
    dest.write_text(GD.replace('%SETUP%',setup),encoding='utf-8',newline='\n')
    f=STORE/(tag+str(n)+'.json')
    sec,msg=engine('trial_'+tag+str(n),TESTNAME,[f.as_posix(),n,steps]+(more or []),game=root)
    rows=read(f)
    assert len(rows)==steps
    details(rows,tag,n)
    return rows
def details(rows,tag,n):
    a=np.array(rows,dtype=float)
    b=a[5:]
    q=lambda v: np.percentile(v/1000,[50,95,100],method='nearest').round(2).tolist()
    print(tag,n,q(b[:,1]),'avg',round(b[:,1].mean()/1000,2),'plan',int(b[:,5].max()),'beh+move',q(b[:,3]),'combat',q(b[:,4]),'peak sites',int(b[:,6].max()),'end',rows[-1][8:11],flush=True)
def equal(a,b):
    d=[(i[0],i[5:],j[5:]) for i,j in zip(a,b) if i[5:]!=j[5:]]
    print('mismatches',len(d),d[:1])
    return not d
if __name__=='__main__':
    for req in sys.argv[1:]:
        key,tag,n,*steps=req.split('/')
        a=measure(dict(base=CAPTURE,measure=PROFILE,opt=CAND)[key],tag,int(n),int(steps[0]) if steps else 40)
        f=STORE/('original'+n+'.json')
        if tag!='original' and f.exists(): equal(a,read(f))
