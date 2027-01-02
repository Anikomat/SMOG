extends "study.gd"
## Controlled encounter. Four already-occupied BMPs meet a static armored
## group at a fixed range. All modes use the real A and S order paths.
const MODES:=["live","sight","scouts","range","range_sight","react"]
class RangeCover extends "res://sim/defilade.gd":
	var reactive:=false
	var side:=0
	var extras:=0
	func find_threat(b,u:Squad) -> Squad:
		var base=super.find_threat(b,u)
		if base or u.team!=side or not u.people.foot or u.riding_car(): return base
		if reactive and (b.time-u.last_hit>15 or b.time-u.last_escape<50): return null
		var best:=0.
		var target:Squad
		var actual=ready(u,b.data.units.size()).guns
		for v in b.living:
			if v.team==side or v.hp<=0 or v.embarked() or v.seen<b.time: continue
			var d:float=u.pos.distance_to(v.pos)
			var weight:=danger(v,u,d)
			if weight<=best: continue
			var able:=false
			for w in actual:
				if w.min<=d and d<=w.range and effect(u,v,w,d)>=.36:
					able=true
					break
			if able or not Geometry.visible(b,v.pos,v,u): continue
			best=weight
			target=v
		if target: extras+=1
		return target

func encounter(layout:int,side:int,seed_id:int,policy:int,distance:int,seconds:int):
	var scene=arena(layout if layout in [2,3] else 0,side)
	if layout==4:
		# A side strip starts near the attackers and stops short of the
		# defenders. Its location is the same under all policy variants.
		var start:=floori((PIN.x-distance*.5)/8.)
		for x in range(start+1,start+1+mini(27,distance/24)):
			for y in range(52,56): scene.grid[(119-x if side else x)+120*y]=2
	var b=B.new(seed_id,scene)
	b.configure_versus(false)
	b.income=0.
	b.air.auto_enabled=false
	if policy in [1,2,4]:
		b.weapons=Profile.new(LENGTH)
		b.weapons.specialists=policy==2
	if policy in [3,4,5]:
		b.defilade=RangeCover.new()
		b.defilade.reactive=policy==5
		b.defilade.side=side
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_id
	var g=b.groups[side]
	var enemy=b.groups[1-side]
	var dest:=mirror(PIN,side)
	add(b,g,[1,0,1,0,1,6,1,7],PIN-Vector2(distance*.5,0),side,true,rng)
	add(b,enemy,[2,1,12,2,1],PIN,side,false,rng)
	var troops:Array=g.units.duplicate()
	var walkers:=troops.filter(func(u):return u.people.foot)
	var vehicles:=troops.filter(func(u):return not u.people.foot)
	var count:=Count.new()
	count.side=side
	b.weapons.recorder=count
	for j in 4:
		var car=vehicles[j]
		var foot=walkers[j]
		foot.ride=weakref(car)
		car.rider=weakref(foot)
		b.transport.sync(foot,car)
		foot.ride_origin=car.pos
		foot.ride_check=b.time+85
	count.observe(0,walkers)
	var route:=PackedVector2Array([dest+Vector2(0,-84),dest+Vector2(0,84)])
	Commands.apply(b,["order",[side],b.ADVANCE,route],side)
	var idle:=0
	var marked:=0
	var exposed:=0
	var down:=0
	var risks:=0
	var out:={}
	var initial:=0
	for u in walkers: initial+=u.people.alive
	var pressures:={}
	for step in seconds*5:
		if step==10 and layout==1: Commands.apply(b,["halt",[side]],side)
		b.step()
		count.observe(b.time,walkers)
		for u in walkers:
			if u.embarked(): continue
			if not out.has(u.id): out[u.id]=roundi(u.pos.distance_to(dest)*2.)
			if u.hp<=0 or u.riding_car() or u.garrison>=0: continue
			if u.prone: down+=1
			if u.seen>=b.time: marked+=1
			if b.time-u.last_hit>15 or u.last_hit_team==side or not u.last_hit_by: continue
			var shooter=u.last_hit_by.get_ref()
			if not shooter or shooter.hp<=0: continue
			# Omniscient after-action accounting; not fed to any policy.
			if shooter.pos.distance_to(u.pos)<=u.model.directRange: continue
			exposed+=1
			pressures[u.id]=true
			if not u.moving:
				idle+=1
				if not u.prone: risks+=1
	var end:=0
	for u in walkers: end+=u.people.alive
	var r={"layout":["advance","stop","grove","blocks","side"][layout],"seed":seed_id,"side":side,"range":distance,"t":seconds,
		"mode":MODES[policy],"inf":4,"allies":initial,"alive":end,"carriers":vehicles.filter(func(u):return u.hp>0).size(),
		"rifles":walkers.filter(func(u):return u.model.id!=7 and count.targets.has(u.id)).size(),
		"rifle_hits":walkers.filter(func(u):return u.model.id!=7 and count.hits.has(u.id)).size(),
		"at_teams":walkers.filter(func(u):return u.model.id==7 and count.targets.has(u.id)).size(),
		"rescues":b.transport.rescues[side],"drops":out.values(),"down":down,"marked":marked,
		"pressured":pressures.size(),"exposed":exposed,"idle":idle,"upright":risks,
		"targeted":count.aimed_after,"received":count.hits_after,"first_hit_count":count.first_contact.size(),
		"outside_range":count.out_of_range,"no_prior_shot":count.silent,"not_moving":count.stationary,
		"first_dead":count.lost,"no_response":count.at_rest,"responded":count.saved,
		"extra":b.defilade.extras if policy in [3,4,5] else 0,
		"foes":enemy.units.size(),"own":int(b.owner[0]==side)}
	print("DATA ",JSON.stringify(r))

func run_job(a:PackedStringArray):
	for seed_id in range(int(a[1]),int(a[1])+int(a[2])):
		for layout in a[4]:
			for side in a[5]:
				for mode in a[6]:
					if not collection_lease.active(): return
					encounter(int(layout),int(side),seed_id,int(mode),[400,700,1000][int(a[0])],int(a[3]))
