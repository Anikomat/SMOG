extends SceneTree
# Measure real displacement, including soldiers closing on a moving formation.
const Battle=preload("res://sim/battle.gd")
const Eras=preload("res://sim/eras.gd")
const AT:=Vector2(158,220)
const TICKS:=50
var checks:=0
var failed:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failed+=1
		if failed<=10: printerr("FAIL ",label)

func course():
	var grid:=PackedByteArray()
	grid.resize(80*80)
	var b:=Battle.new(143,{"extent":640,"grid":grid,"elevation":[]})
	b.pilot=[false,false]
	b.map.budget=64
	b.environment.climate.wet=0.
	b.environment.climate.pack=0.
	return b

func lap(b,sku:int,tile:int) -> Vector3:
	var g=b.groups[0]
	var u=b.spawn(g,sku,AT)
	b.map.tiles.fill(tile)
	u.goals=PackedVector2Array([AT+Vector2.RIGHT*320])
	u.route=u.goals.duplicate()
	# One member starts behind and one starts exactly on his assigned spot.
	if u.people.foot:
		u.people.pos[0]-=Vector2.RIGHT*12.
		u.people.prev[0]=u.people.pos[0]
	var peak:=0.
	var error:=0.
	for k in TICKS:
		b.time=k+1
		b.move(u,g)
		u.orient(b.time)
		if u.people.foot:
			u.people.follow(b,u)
			for j in u.people.alive:
				peak=maxf(peak,u.people.pos[j].distance_to(u.people.prev[j])/Battle.DT)
			error=u.people.pos[0].distance_to(u.pos+u.people.offset[0])
	var value:=Vector3((u.pos.x-AT.x)/(TICKS*Battle.DT),peak,error)
	g.units.clear()
	b.living.clear()
	return value

func _init():
	var b=course()
	for era in 3:
		for tile in [0,1,2,3,4,6]:
			var rate:=INF
			for kind in [1,8,9]:
				rate=minf(rate,lap(b,Eras.sku(kind,era),tile).x)
			for kit in [0,6,7]:
				var foot:=lap(b,Eras.sku(kit,era),tile)
				var tag:="%s tile=%d kit=%d"%[Eras.LABELS[era],tile,kit]
				check(foot.x>0. and foot.x*1.85<rate,tag+" cruise")
				check(foot.y>foot.x and foot.y*1.42<rate,tag+" local steps")
				check(foot.z<12. and foot.z>=0.,tag+" regroups")
				if era==Eras.MID and kit==0:
					print("PACE %s cruise %.3f catch-up %.3f mech %.3f gap %.2f"%[tag,foot.x,foot.y,rate,foot.z])
	print("PACE checks ",checks," failures ",failed)
	quit(int(failed>0))