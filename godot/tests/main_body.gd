extends SceneTree
const Session=preload("res://sim/session.gd")
const Battle=Session.Battle
const R=Battle.Reinforcements
const Arenas=preload("res://tests/arenas.gd")
var checks:=0
var errors:=0

func check(ok:bool,label:String):
	checks+=1
	if ok: return
	if errors<6: printerr("FAIL ",label)
	errors+=1

func _init():
	var s:=Session.new(Arenas.arena(305,0))
	var b:=s._battle
	var g:=b.groups[0]
	b.pilot=[false,false]
	g.expand([2,2,2,2,2,2,2,2,2,2])
	var top:=Vector2(96,60)
	var low:=Vector2(110,310)
	for i in 10:
		var u:=b.spawn(g,2,(low if i<2 else top)+Vector2(6*i,0),g.arrivals[0])
		u.in_body=i<2
		u.joined=i<2
		u.staging=i>=2
	g.center=low
	R.track_body(g,1)
	check(g.badge_unit().pos.y>250.,"waiting wave cannot take the badge")
	for u in g.units: u.staging=false
	R.track_body(g,2)
	var view:=s._snapshot(false)
	check(g.center.y<100. and g.units[2].in_body and not g.units[0].in_body,"eight released vehicles win over two veterans")
	check(view.pos[view.groups[0].anchor_row]==g.capture_position() and g.capture_position().y<100.,"visible badge and capture pin switch together")
	check(view.groups[0].center==g.center and g.joined_ratio()==1.,"new body is credited and old slots stay joined")
	for i in range(4,10): g.units[i].hp=0.
	b.recover()
	check(g.capture_position().y<100.,"same size keeps previous cluster")
	g.units[2].hp=0.
	b.recover()
	check(g.capture_position().y>250. and g.center.y>250.,"casualties switch the marker before the next capture")
	# The same row coordinates and flags can be reused across stationary
	# frames, without retaining dead units or hiding a moving straggler.
	for i in 6: R.track_body(g,i)
	g.units[-1].pos=low+Vector2(20,0)
	R.track_body(g,10)
	check(g.units[-1].in_body,"moving element invalidates stationary cluster")
	var native:=R.native_body
	if native:
		var rng:=RandomNumberGenerator.new()
		rng.seed=48314
		for i in 26: b.spawn(g,2,top)
		for tick in 250:
			var flags:=PackedByteArray()
			var origin:=Vector2(rng.randi_range(1,370),rng.randi_range(1,370))
			for u in g.units:
				u.pos=Vector2(rng.randi_range(1,370),rng.randi_range(1,370))
				flags.append(rng.randi_range(0,3))
				u.staging=rng.randf()<.12
			var reference:=[]
			for accelerated in [false,true]:
				g.center=origin
				g.body_changed=true
				for j in g.units.size():
					g.units[j].in_body=bool(flags[j]&1)
					g.units[j].joined=bool(flags[j]&2)
				R.native_body=accelerated
				R.track_body(g,tick)
				var result:=[g.center,g.capture_position()]
				for u in g.units: result.append(int(u.in_body)+2*int(u.joined))
				if not accelerated: reference=result
				else: check(result==reference,"native component at tick "+str(tick))
	R.native_body=native
	print("MAIN BODY native ",native," checks ",checks," failures ",errors)
	quit(int(errors>0))
