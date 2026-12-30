extends SceneTree
# One assigned air support mission. Contacts are deliberately held in view
# to isolate target choice, the release envelope, damage and safe separation.
const B=preload("res://sim/battle.gd")
const C=B.Catalog
const Jet=B.Airspace.Jet

func arena(seed_value:int,extent:int):
	var grid:=PackedByteArray()
	grid.resize((extent/8)**2)
	var height:=PackedInt32Array()
	height.resize(grid.size())
	var b:=B.new(seed_value,{"extent":extent,"grid":grid,"elevation":height,"points":[[extent/2,extent/2,-1]],
		"entries":[[[1,40],[1,extent/2],[1,extent-40]],[[extent-1,40],[extent-1,extent/2],[extent-1,extent-40]]]})
	b.pilot=[false,false]
	b.air.auto_enabled=false
	b.income=0
	for g in b.groups:
		g.feed=false
		g.replenish=false
	return b

func add(b,t:int,model:int,pos:Vector2):
	var g=b.groups[t]
	g.size+=1
	g.roster.append(model)
	return b.spawn(g,model,pos)

func trial(team:int,era:int,key:int,kind:int):
	var size:int=[1000,1600,2000,4000][key%4]
	var b=arena(51971+key,size)
	var a=b.air
	var enemy:=1-team
	var loc:=Vector2(size*(.632 if team==0 else .368),size*.635)
	var axis:=Vector2.RIGHT*(1 if team==0 else -1)
	var primary=add(b,enemy,kind,loc)
	var lure=add(b,enemy,2,loc-axis*79.)
	var other=add(b,enemy,5,loc+Vector2(0.,86.))
	var id=a.buy(b,team,C.STRIKER,true,era)
	var f=a.flights[id]
	a.assign(b,team,id,C.CAS,a.region(loc))
	var plan:={}
	var first:={}
	var starts:={}
	var arrivals:={}
	var minimum:=INF
	var maximum:=0.
	var closest:=INF
	var spread:=0.
	var first_fired:=-1
	for tick in 260:
		for u in [primary,lure,other]:
			if u.hp<=0.: continue
			u.seen=b.time+8
			if u!=primary or kind not in [C.GUN,C.SAM]: u.last_clash=b.time
		b.step()
		for p in f.aircraft:
			if not p.active: continue
			if not starts.has(p.id): starts[p.id]=[p.first_tick,p.home,p.turn_before]
			if p.pos.distance_to(loc)<250. and not arrivals.has(p.id): arrivals[p.id]=b.time
			if p.target!=Jet.NO_TARGET and not plan.has(p.id): plan[p.id]=p.target
			if p.attacks()>0 and not first.has(p.id):
				first[p.id]=p.last_target
				if first_fired<0: first_fired=p.last_target
		if not starts.is_empty() and a.stats[team].lost+a.stats[team].returned>=4: break
	for i in starts:
		var v=starts[i]
		minimum=minf(minimum,v[0])
		maximum=maxf(maximum,v[0])
		for j in starts:
			if i==j: continue
			closest=minf(closest,v[1].distance_to(starts[j][1]))
			spread=maxf(spread,absf(angle_difference(v[2],starts[j][2])))
	var deltas:Array=arrivals.values()
	var sync:int=deltas.max()-deltas.min() if deltas.size()>1 else -1
	var s:Dictionary=a.stats[team]
	var result={"id":key,"team":team,"era":era,"size":size,"type":kind,
		"firstTargets":plan.values().count(primary.id),"firstRelease":int(first_fired==primary.id),"shotsOn":first.values().count(primary.id),
		"startCount":starts.size(),"delay":maximum-minimum,"entryGap":closest if closest<INF else 0.,"headingGap":rad_to_deg(spread),
		"arrivals":arrivals.size(),"arriveSpan":sync,"hits":s.assist,"hp":primary.hp,"lost":s.lost,"shot":s.strikes,"damage":s.support,"kills":int(primary.hp<=0.),"tk":b.discipline.cost[team]}
	return result

func _init():
	var args:=OS.get_cmdline_user_args()
	var n:=int(args[0]) if args.size() else 1
	for kind in [C.GUN,C.SAM,2]:
		for seed_value in n:
			for t in 2:
				print("RUN ",JSON.stringify(trial(t,(seed_value/4)%3,seed_value,kind)))
	print("AIR STUDY ",n*6)
	quit()
