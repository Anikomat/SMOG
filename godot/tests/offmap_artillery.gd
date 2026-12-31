extends SceneTree
const Battery=preload("res://sim/offmap_artillery.gd")
const Cues=preload("res://view/artillery_salvo.gd")
const Effects=preload("res://view/effects.gd")
const Battle=preload("res://sim/battle.gd")
const Frame=preload("res://sim/frame_projection.gd")
const POINT:=Vector2(240,240)
var checks:=0
var failures:=0

class Indicators:
	var frame:={"tick":0}
	var big_map:=false
	var interp:=.5
	var scale_factor:=1.
	func pixel_block(_r,_ink): traces+=1
	var GOLD:=Color.YELLOW
	var RED:=Color.RED
	var traces:=0
	var field:
		get: return self
	func screen(p:Vector2) -> Vector2:
		return p
	func pixel_trace(_a,_b,_ink,_width):
		traces+=1

func check(value:bool,label:String):
	checks+=1
	if not value:
		failures+=1
		if failures<=10: printerr("FAIL ",label)

func field() -> Battle:
	var tiles:=PackedByteArray()
	var heights:=PackedInt32Array()
	tiles.resize(60*60)
	heights.resize(tiles.size())
	var b:=Battle.new(351,{"extent":480,"grid":tiles,"elevation":heights,"points":[[30,30,-1]],
		"entries":[[[1,40],[1,240],[1,440]],[[479,40],[479,240],[479,440]]]})
	b.pilot=[false,false]
	b.air.auto_enabled=false
	return b

func run(side:int):
	var b:=field()
	var a:=Battery.new(side)
	var cues:=Cues.new()
	var c:=Indicators.new()
	var effects:=Effects.new()
	var initial:=a.snapshot(b)
	for key in ["due","impact","end"]: check(initial[key]==-1,key+" sentinel")
	check(initial.available==450 and not a.request(b,POINT),"opening 90s")
	b.time=Battery.INITIAL-1
	check(not a.ready(b),"last locked tick")
	b.time+=1
	check(a.ready(b) and Battery.RADIUS==160. and Battery.ROUNDS==38,"320m unchanged rounds")
	b.escalation.level=6
	check(not a.request(b,POINT),"invalid level")
	for level in [5,4,3,2,1]:
		b.escalation.level=level
		check(a.ready(b),"unlocked at "+str(level))
	b.escalation.level=5
	check(not a.request(b,Vector2.INF) and not a.request(b,Vector2(-1,240)),"invalid target")
	b.time+=21
	var state:=b.rng.state
	check(a.request(b,POINT) and not a.request(b,POINT),"one strike")
	check(b.rng.state==state,"independent pattern RNG")
	check(a.due==b.time+Battery.WARNING and a.end-a.due==Battery.DURATION,"schedule")
	check(not b.environment.inside(a.origin) and (a.origin.x<0)==(side==0),"friendly edge")
	var own:=b.spawn(b.groups[side],5,POINT+Vector2(3,0))
	var foe:=b.spawn(b.groups[1-side],5,POINT-Vector2(3,0))
	var safe:=b.spawn(b.groups[1-side],5,POINT+Vector2(0,Battery.RADIUS+4))
	var sky:=b.spawn(b.groups[1-side],18,POINT)
	sky.altitude=40.
	foe.seen=-1
	var witness:=Battery.new(side)
	check(witness.request(b,POINT) and witness.locations==a.locations and witness.ticks==a.ticks,"no tracking")
	var launched:=0
	var indicators:=false
	for tick in range(b.time,a.end+2):
		b.time=tick
		b.weapons.shots.clear()
		a.step(b)
		a.step(b)
		var s:=a.snapshot(b)
		c.frame.tick=tick
		c.traces=0
		cues.draw(c,s)
		if c.traces>4: indicators=true
		var visible:=0
		for incoming:Vector3 in s.incoming:
			var left:=incoming.z-tick-c.interp
			var p:=Vector2(incoming.x,incoming.y)
			if left<0. or left>Battery.FLIGHT: continue
			var head:=Cues.descent(p,a.origin.direction_to(a.target),left,c.scale_factor)
			if Cues.Shell.VIEW.grow(42.).has_point(head): visible+=1
		check(c.traces==7*visible,"each visible round has one body, glint and short trail")
		for shot:Array in b.weapons.shots:
			effects.add(shot)
			check(shot[0]==a.origin and shot[1]==a.locations[launched] and shot[3]==side,"flight identity")
			check(is_equal_approx(shot[5][2],(a.ticks[launched]-tick)*b.DT),"flight time")
			launched+=1
		if tick<a.due:
			check(a.impact==-1 and b.environment.impacts==0,"no damage during warning")
		elif tick==a.due:
			check(own.hp<own.model.hp and foe.hp<foe.model.hp,"area damage both sides")
			check(foe.last_hit_team==side and own.last_hit_team==side and foe.seen<tick,"attribution without sight")
			check(b.discipline.loss[side]>0. and b.discipline.loss[1-side]==0.,"friendly fire")
			check(b.discipline.causes[side].has("artillery") and b.discipline.from_air[side]==0.,"exclude from air training")
			check(a.impact==a.due,"actual first impact")
	check(indicators and launched==Battery.ROUNDS and a.landed==launched,"forecast and count")
	check(b.environment.impacts==launched and not b.environment.scars.is_empty(),"terrain and no duplicate hits")
	check(safe.hp==safe.model.hp and sky.hp==sky.model.hp,"outside radius and aircraft")
	check(a.ticks[-1]==a.end-1,"last impact")
	for i in Battery.ROUNDS:
		check(a.locations[i].distance_to(a.target)+Battery.HE.blast<=Battery.RADIUS+.001,"envelope")
		if i>0: check(a.ticks[i]>a.ticks[i-1] and a.ticks[i]-a.ticks[i-1]<=6,"staggered timing")
	b.time=a.available-1
	check(not a.ready(b),"cooldown")
	b.time+=1
	b.escalation.level=1
	check(a.request(b,Vector2.ZERO) and a.impact<0 and a.landed==0,"D1 reuse")
	for p in a.locations: check(b.environment.inside(p),"edge")
	b.time=a.available
	b.winner=0
	check(not a.ready(b),"end of battle")

func integrated():
	var b:=field()
	for g in b.groups:
		g.feed=false
		g.replenish=false
	var hidden:=b.spawn(b.groups[1],5,POINT)
	hidden.seen=-1
	b.time=Battery.INITIAL
	check(b.support.request(b,0,"artillery",POINT),"D5 request")
	check(b.support.request(b,1,"artillery",Vector2(82,86)),"independent batteries")
	var counts:=[0,0]
	var seen:={}
	for i in Battery.WARNING+Battery.DURATION:
		b.step()
		var frame:=Frame.new().build(b,true,seen)
		check(frame.pos.is_empty(),"off-map fire is not an observer")
		for shot:Array in frame.shots:
			if shot[2]=="shell": counts[shot[3]]+=1
		for s:Dictionary in frame.defcon.batteries:
			check(s.due==Battery.INITIAL+Battery.WARNING and not s.ready,"projected cooldown")
			check(s.impact==(-1 if b.time<s.due else s.due),"projected impact")
	check(counts==[Battery.ROUNDS,Battery.ROUNDS],"all salvos projected")
	check(hidden.hp<hidden.model.hp,"real battle resolves hidden damage")

func _init():
	for team in 2: run(team)
	integrated()
	print("OFFMAP ",checks," checks ",failures," failures")
	quit(int(failures>0))
