extends SceneTree
## Repeat three orders from order_field.gd with the same roster and entry.
## Count arrival from b.step() number one, including formation at the gate.
const Field=preload("res://tests/order_field.gd")
const B=Field.B
var failures:=0
var checks:=0

func check(ok:bool,why:String):
	checks+=1
	if ok: return
	failures+=1
	if failures<10: printerr("FAIL ",why)

func hillside():
	var s:=Field.prepare("lake",B.ADVANCE,0,8,true)
	var b=s._battle
	var g=b.groups[0]
	var original:int=g.order_id
	var last:=Vector2.INF
	var distance:=0.
	var furthest:=0
	var arrival:=-1
	var boarded:=false
	var crossed:=false
	var seen:=0
	var early:=0.
	for n in 3150:
		b.step()
		for u in g.units:
			if u.slot!=15: continue
			check(u.people.foot and u.model.id==6,"same MG role")
			check(g.order_id==original,"no replacement orders")
			if u.embarked(): boarded=true
			elif boarded and b.map.tiles[b.map.index(u.pos)]==4: crossed=true
			if boarded and not u.embarked():
				if last.is_finite(): distance+=u.pos.distance_to(last)
				last=u.pos
				furthest=maxi(furthest,u.route_attempt)
			if n==1999: early=u.pos.distance_to(u.goals[-1])
			seen+=1
			if u.leg>=u.goals.size() and not u.embarked():
				arrival=b.time
				break
		if arrival>=0: break
	check(seen>500 and boarded and crossed,"ride and dismount on a mountain approach")
	check((arrival>0 and arrival<2000) or early<38.,"within 76 m after 400 seconds")
	check(arrival>0 and arrival<2350,"no prolonged reversal on the hill")
	check(distance>10. and distance<150.,"bounded detour on foot after dismount")
	check(furthest<5,"route does not flip repeatedly")
	print("LAKE uphill on foot travelled ",distance," attempts ",furthest," arrival ",arrival," gap at 2000 ",early)

func gate():
	# One failed route on leaving the gate should not turn an entire
	# mechanized advance into a forced march behind an empty BMP.
	var s:=Field.prepare("plains",B.ADVANCE,1,2,true)
	var b=s._battle
	var g=b.groups[0]
	var boarded:=0
	var walked:=0.
	var rides:=0
	var inside:=false
	var arrival:=-1
	for n in 1500:
		b.step()
		for u in g.units:
			if u.slot!=15: continue
			if u.embarked():
				if not inside: rides+=1
				boarded+=1
			else: walked+=u.pos.distance_to(u.prev)
			inside=u.embarked()
			if not inside and u.leg>=u.goals.size():
				arrival=b.time
				break
		if arrival>=0: break
	check(rides==1 and boarded>400,"one sustained lift from the gate")
	check(walked>0. and walked<120.,"dismount for final approach")
	check(arrival>0 and arrival<1500,"AT squad reaches the line with the group")
	print("PLAINS AT seated ",boarded," walked ",walked," arrival ",arrival)

func corner():
	# A BRDM negotiating a narrow gap between buildings in a column.
	var s:=Field.prepare("basin",B.COLUMN,1,2,true)
	var b=s._battle
	var g=b.groups[0]
	var arrival:=-1
	var legs:=0
	var last_attempt:=0
	var retries:=0
	for n in 1750:
		b.step()
		for u in g.units:
			if u.slot!=8: continue
			var yaw:=angle_difference(u.turn_from,u.heading)
			var axis:=Vector2.from_angle(u.turn_from+.5*yaw)
			var delta:Vector2=u.pos-u.prev
			var radius:float=u.model.wheel_radius
			check(radius>0. and delta.length()+.00025>=2.*radius*absf(sin(yaw*.5)),"no pivot under wheel power")
			check(absf(delta.cross(axis))<.0004,"no lateral slip")
			check(absf(yaw)<=u.model.hull_step/u.crew_delay()+.00001,"steering rate")
			check(b.map.passable(u.prev,u.pos,u.swim,u.clearance),"clear vehicle footprint")
			check(u.leg>=legs and u.leg<=legs+1,"respect column marks")
			legs=u.leg
			if u.route_attempt>last_attempt: retries+=1
			last_attempt=u.route_attempt
			if u.leg>=u.goals.size():
				arrival=b.time
				break
		if arrival>=0: break
	check(arrival>0 and arrival<1600 and legs==8,"complete eight-point route")
	check(retries<40,"no cycle at the wall")
	print("BASIN BRDM attempts ",retries," legs ",legs," arrival ",arrival)

# Optional per-map audit. Count at most one rise per unit per tick,
# even if consecutive parts of a drive manoeuvre both request a retry.
func survey(area:String):
	var rises:=0
	var on_time:=0
	var complete:=0
	for mode in [B.MOVE,B.ADVANCE,B.COLUMN]:
		for entry in [1,0]:
			var s:=Field.prepare(area,mode,entry,2 if entry else 8,true)
			var b=s._battle
			var g=b.groups[0]
			var last:={}
			var arrived:={}
			var limit:=int(b.map.extent*.82)+230
			for n in 2*limit:
				b.step()
				for u in g.units:
					if arrived.has(u.slot): continue
					if u.route_attempt>last.get(u.slot,0): rises+=1
					last[u.slot]=u.route_attempt
					if not u.goals.is_empty() and u.leg>=u.goals.size() and not u.embarked():
						arrived[u.slot]=b.time
						if b.time<=limit: on_time+=1
				if arrived.size()==20: break
			complete+=arrived.size()
	print("DETOURS ",area," onTime ",on_time," complete ",complete," rises ",rises)
	check(complete==120,"all units accounted for on "+area)

func _init():
	var args:=OS.get_cmdline_user_args()
	if "--survey" in args:
		survey(args[-1])
		quit(int(failures>0))
		return
	hillside()
	gate()
	corner()
	print("FIELD DETOURS checks ",checks," failures ",failures)
	quit(int(failures>0))
