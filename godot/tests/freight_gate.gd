extends SceneTree
## A deterministic one-gate freight convoy. Observe the complete drive,
## including swept bumper separation and the empty return to the reserve.
const Battle=preload("res://sim/battle.gd")
const Maps=Battle.Maps
const Supply=Battle.Rotation.FieldSupply
var failures:=0

func add(b,g,id:int,p:Vector2):
	g.size+=1
	g.roster.append(id)
	var at:Vector2=p if b.map.passable(p,p,false,1.05) else b.map.landing(p,false,b.seq,1.05)
	var u=b.spawn(g,id,at)
	u.cooldown.fill(9999.)
	return u

func exercise(s:int,traffic:bool,spacing_delta:=0.,count:=7,stagger:=.7,depth:=340.):
	var b:=Battle.new(s,Maps.load_map(Maps.folder("freight"),true,false))
	b.pilot=[false,false]
	b.income=0.
	b.money=[0.,0.]
	b.air.auto_enabled=false
	var side:=s%2
	var sign_x:=1. if side==0 else -1.
	var gate:=Vector2(3. if not side else b.map.extent-3.,clampf(float(b.data.entries[side][s/2%3][1]),110.,890.))
	var ahead:=Vector2(sign_x,0.)
	var front:=gate+ahead*depth
	var g=b.groups[side]
	g.replenish=false
	var tanks:=[]
	var trucks:=[]
	var heavy:=[]
	for i in 6:
		var tank=add(b,g,[2,10,11][i%3],front+Vector2(0.,(i-2.5)*8.))
		tank.joined=true
		tank.in_body=true
		tanks.append(tank)
	b.issue(g,b.HOLD,PackedVector2Array([front]))
	for i in 6:
		b.time+=5
		trucks.append(add(b,g,[5,16,17][i%3],gate))
		Supply.step(b,g)
	for i in 35: b.step()
	var empty:int=g.parked.size()
	for i in 4: tanks[i].ammo=10. if i==3 else 0.
	if traffic:
		var convoy=b.create(side,"Heavy",1)
		convoy.feed=false
		convoy.replenish=false
		for i in count:
			var spacing:=spacing_delta+8.25+float((s/2)%3)*.54
			var at:=gate+ahead*(12.+(count-1.-i)*spacing)+Vector2(0.,float(i%2)*stagger)
			heavy.append(add(b,convoy,[2,11,10,15,2,11,10][i],at))
		b.issue(convoy,b.MOVE,PackedVector2Array([gate+ahead*410.]))
	var peak:=0
	var long_stops:=0
	var longest:=0
	var delivered:=-1
	var close:=INF
	var done:=false
	var waiting:={}
	var anchors:={}
	var releases:=[]
	var cycles:=0
	var slow:={}
	var rolling:={}
	var old:int=g.parked.size()
	# A pending drive past this deadline is a liveness failure. A wait
	# that clears is a queue, even if it took more than ten seconds.
	for tick in range(1,2601):
		b.step()
		if old>g.parked.size(): releases.append(tick)
		old=g.parked.size()
		var credit:=0.
		for t in trucks: credit+=t.delivered
		if delivered<0 and credit>=390.: delivered=tick
		var arrived:=0
		for t in heavy:
			if t.leg>=t.goals.size(): arrived+=1
		done=arrived==heavy.size() and delivered>=0 and old==empty
		peak=maxi(peak,empty-old)
		for i in b.living.size():
			var u=b.living[i]
			for j in i:
				var v=b.living[j]
				if u.pos.distance_squared_to(v.pos)>144.: continue
				var r:Vector2=u.prev-v.prev
				var d:Vector2=u.pos-v.pos-r
				var t:=clampf(-r.dot(d)/maxf(.00001,d.length_squared()),0.,1.)
				var gap:float=(r+d*t).length()-(1.14 if u.role==2 else .89)-(1.14 if v.role==2 else .89)
				close=minf(close,gap)
			if u.leg>=u.goals.size() or u.pos.distance_to(u.goals[-1])<24.:
				waiting[u.id]=0
				anchors[u.id]=u.pos
				rolling[u.id]=false
				slow[u.id]=0
				continue
			var speed:float=u.pos.distance_to(u.prev)/Battle.DT
			if speed>=2.8:
				if slow.get(u.id,0)>=5: cycles+=1
				rolling[u.id]=true
				slow[u.id]=0
			elif speed<.65 and rolling.get(u.id,false): slow[u.id]=slow.get(u.id,0)+1
			elif slow.get(u.id,0)<5: slow[u.id]=0
			if u.pos.distance_squared_to(anchors.get(u.id,u.pos))>=1. or not anchors.has(u.id):
				anchors[u.id]=u.pos
				waiting[u.id]=0
			else:
				waiting[u.id]=waiting.get(u.id,0)+1
				longest=maxi(longest,waiting[u.id])
				if waiting[u.id]==50: long_stops+=1
		if done: break
	if not done:
		var blocked:=false
		for u in b.living:
			if waiting.get(u.id,0)>=100:
				blocked=true
				printerr("STUCK hull ",u.id," stationary ticks ",waiting[u.id])
		printerr("FAIL suspected deadlock" if blocked else "FAIL service timeout")
	print("GATE ",s," mixed ",traffic," delivered ",delivered," total ",b.time-65," peak ",peak," release ",releases," cycles ",cycles," waits ",long_stops," longest ",longest," gap ",snappedf(close,.001)," crashes ",b.discipline.crashes[side]," complete ",done)
	# Keep the known pivot site below ten seconds. A 15-second wait
	# elsewhere is a congestion regression even if the convoy finishes.
	if not done or close<-.001 or b.discipline.crashes[side]>0 or longest>75 or (s==2800201 and longest>=50) or empty!=6 or peak!=3 or releases!=[5,30,55]:
		failures+=1
		printerr("FAIL gate safety or completion ",s)

func _init():
	var args:=OS.get_cmdline_user_args()
	var extended:="--all" in args
	exercise(2800201,false)
	for s in ([2800200,2800201,2800202,2800203,2800204,2800205] if extended else [2800201,2800203]): exercise(s,true)
	# A returning truck beside a pivoting tracked vehicle. The second
	# convoy creates a three-point turn between two service vehicles.
	exercise(2800204,true,-.5)
	exercise(2850004,true,.8,6,.8,329.)
	# A stationary truck turning across the convoy cannot move until
	# the tracks beside it clear the junction.
	exercise(2850811,true,.3,6,.85,337.)
	print("FREIGHT GATE failures ",failures)
	quit(int(failures>0))
