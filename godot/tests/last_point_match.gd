extends SceneTree
## Full-length match. Both pilots run the armies. The only scripted orders
## are legal player strikes against surviving flags as the launcher reloads.
const Session=preload("res://sim/session.gd")
const Maps=Session.Battle.Maps
const DM=Session.Battle.Deathmatch

func forces(b) -> Array:
	var n:=[0,0]
	for u in b.living:
		if DM.fighter(u): n[u.team]+=1
	return n

func _init():
	var s:=Session.new(Maps.load_map(Maps.folder("freight")))
	var b:=s._battle
	b.pilot=[true,true]
	var active:=b.points.size()
	var issued:=0
	var sequence:=-1
	var funds:=[]
	var scores:=[]
	var ok:=true
	var after:=-1
	for tick in 22500:
		b.step()
		if b.strike.ready(b):
			# Destroy contestable central flags first. If a red missile is
			# already covering a flag, spare it until the next pass.
			var target:=-1
			var rank:=-1
			for i in b.points.size():
				if not b.point_masks[i]: continue
				var other=b.support.nukes[1]
				if other.impact<0 and other.due>=0 and other.target.distance_to(b.points[i])<=b.ranges.core: continue
				var value:=3 if b.point_masks[i]==3 else (2 if b.scoring_point(0,i) else 1)
				if value>rank:
					rank=value
					target=i
			if target>=0:
				s._apply(["nuclear",b.points[target]])
				ok=ok and b.strike.due==b.time+b.strike.WARNING
				issued+=1
		var flags:int=b.point_masks.size()-b.point_masks.count(0)
		if flags!=active:
			active=flags
			print("FLAGS ",active," tick ",b.time," forces ",forces(b)," scores ",b.scores)
		ok=ok and b.deathmatch==(active==0)
		if b.deathmatch:
			if sequence<0:
				sequence=b.seq
				funds=b.money.duplicate()
				scores=b.scores.duplicate()
				after=b.map.craters.size()
				ok=ok and b.income==0. and b.groups.all(func(g):return not g.replenish and g.arrivals.is_empty())
			ok=ok and b.seq==sequence and b.money==funds and b.scores==scores and not b.strike.ready(b) and not b.support.nukes[1].ready(b)
			if b.time%500==0: print("DUEL tick ",b.time," forces ",forces(b)," positions ",b.living.size()," shots ",b.weapons.fired)
		if b.winner>=0 or not ok: break
	var final:=forces(b)
	ok=ok and b.deathmatch and b.winner>=0 and issued>1 and b.map.craters.size()>=after
	if b.winner==2: ok=ok and final==[0,0]
	elif b.winner>=0: ok=ok and final[b.winner]>0 and final[1-b.winner]==0
	if not ok:
		for u in b.living:
			if DM.fighter(u): print("REMAIN ",u.team," ",u.model.sku," pos ",u.pos," hp ",u.hp," last shot ",u.last_shot," seen ",u.seen," state ",u.state," leg ",u.leg," of ",u.goals.size()," mode ",b.groups[u.group].mode)
		printerr("FAIL last-point match")
	print("LAST POINT tick ",b.deathmatch_at," winner ",b.winner," end ",b.time," forces ",final," player launches ",issued," craters ",b.map.craters.size()," OK ",ok)
	quit(int(not ok))
