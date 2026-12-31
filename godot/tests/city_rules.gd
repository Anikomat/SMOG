extends SceneTree
const Session=preload("res://sim/session.gd")
const B=Session.Battle
const Arena=preload("res://tests/arenas.gd")
const Storm=preload("res://sim/snow_front.gd")
const Hud=preload("res://view/hud_layout.gd")
const Nuclear=preload("res://sim/nuclear_strike.gd")
var checks:=0
var failures:=0

func check(ok:bool,why:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)

func scenario() -> Session:
	var data:=Arena.arena(7914,0)
	data.grid.fill(0)
	var session:=Session.new(data)
	session._battle.pilot=[false,false]
	session._battle.air.auto_enabled=false
	return session

func settings():
	var session:=scenario()
	var b=session._battle
	session.apply_options({"opening":3000,"rate":1.75,"duration":15})
	check(b.time_limit==4500 and b.starting_cash==3000 and b.income==1.75,"opening options")
	for m in B.Maps.MINUTES:
		session._apply(["duration",m])
		check(session._snapshot(false).time_limit==m*300,"snapshot "+str(m))
	session._apply(["duration",15])
	for invalid in [-1,1,80,600,"25",null,INF]:
		session._apply(["duration",invalid])
		check(b.time_limit==4500,"invalid duration "+str(invalid))
	b.time=1
	session._apply(["duration",60])
	session._apply(["opening",60])
	session._apply(["rate",3.])
	check(b.time_limit==4500 and b.income==1.75 and b.starting_cash==3000,"round locks all three")
	b.scores=[8,1]
	b.time=4475
	b.capture()
	check(b.winner<0,"time has not elapsed")
	b.time+=25
	b.capture()
	check(b.winner==0,"expiry uses current score")
	session=scenario()
	b=session._battle
	session.apply_options({"duration":15})
	b.owner.fill(-1)
	b.scores=[15,15]
	b.time=4500
	b.capture()
	check(b.winner<0 and Hud.round_clock(session._snapshot(false)).begins_with("加时"),"tied games change the clock at expiry")
	b.time+=25
	b.scores[1]+=1
	b.capture()
	check(b.winner==1 and Hud.round_clock(session._snapshot(false)).ends_with("00:05"),"next lead decides overtime")
	session=scenario()
	b=session._battle
	session.apply_options({"duration":0})
	b.time=36000
	b.scores=[2,11]
	b.capture()
	check(b.winner<0,"no arbitrary limit for unlimited")
	b.scores[1]=b.victory_target
	b.capture()
	check(b.winner==1,"score victory still active")

func territory():
	var f=scenario()._battle.front
	var cell:int=f.cell(Vector2(220,240))
	var links:PackedInt32Array=f.neighbors[cell]
	var candidates:={cell:true}
	for row in [
		[[0,1,2],[],1], [[],[3,4,5],2], [[2,3],[],1], [[],[0,5],2],
		[[0,4],[5],1], [[1],[0,3],2], [[0,1],[4],0], [[1,4],[0,3],0], [[1],[],0]
	]:
		f.zones.fill(0)
		f.inferred.clear()
		for i in row[0]: f.zones[links[i]]=1
		for i in row[1]: f.zones[links[i]]=2
		f.close_gaps(candidates,{})
		check(f.zones[cell]==row[2],"flank geometry "+str(row))
	f.zones.fill(0)
	f.zones[links[2]]=1
	f.zones[links[3]]=1
	f.close_gaps(candidates,candidates)
	check(f.zones[cell]==0,"occupied cell protected")
	f.dry[cell]=0
	f.close_gaps(candidates,{})
	check(f.zones[cell]==0,"no crossing a water cell")
	f.dry[cell]=1
	f.inferred[links[3]]=true
	f.close_gaps(candidates,{})
	check(f.zones[cell]==0,"inferred cell cannot propagate another claim")

func vanguard():
	var points:=PackedVector2Array()
	var ids:=PackedInt32Array()
	for j in 10:
		points.append(Vector2(j*20,0))
		ids.append(j)
	points.append(Vector2(810,0))
	ids.append(10)
	var p=Session.FrameProjection
	check(p.badge_row(points,ids,Vector2.RIGHT)==8,"attack leader excludes outlier")
	check(p.badge_row(points,ids,Vector2.LEFT)==2,"retreat reversed")
	var s:=scenario()
	var b=s._battle
	var g=b.groups[0]
	g.replenish=false
	g.feed=false
	for j in 10:
		var sku:=5 if j==0 else 2
		g.size+=1
		g.roster.append(sku)
		b.spawn(g,sku,Vector2(75+j*28,220))
	g.units[1].staging=true
	g.center=Vector2(200,220)
	b.activate(g,B.MOVE,PackedVector2Array([Vector2(422,220)]))
	var frame:=s._snapshot(false)
	var head:int=frame.groups[0].anchor_row
	check(head>=0 and frame.pos[head].x>250,"project advancing body")
	b.withdraw(g,Vector2(21,220))
	g.units[1].staging=true
	g.guards.clear()
	frame=s._snapshot(false)
	head=frame.groups[0].anchor_row
	check(head>=0 and frame.pos[head].x<200 and frame.pos[head].x>114,"retreat leads with active bodies")

func snow():
	var b=scenario()._battle
	var m=b.map
	var p:Vector2=Vector2.ONE*m.extent*.5
	var off:=Vector2(153.,0.)
	var flow:=Storm.flood(m,p,Vector2.RIGHT*12.)
	check(Storm.path(flow,off)<Storm.path(flow,-off),"wind affects arrival")
	check(Storm.path(flow,Vector2.ZERO)==0. and is_inf(Storm.path(flow,off*2.)),"bounded source and edge")
	m.tiles.fill(3)
	m.shelter.fill(1.)
	var blocks:=Storm.flood(m,p,Vector2.ZERO)
	m.tiles.fill(1)
	var roads:=Storm.flood(m,p,Vector2.ZERO)
	check(Storm.path(roads,off)<Storm.path(blocks,off),"roads faster than solid blocks")
	check(Storm.reach(0.)<Storm.reach(.4) and Storm.reach(.4)<Storm.reach(1.),"gradual area increase")

func dust():
	var s:=scenario()
	var b=s._battle
	b.escalation.level=1
	var support=b.strike
	check(not support.request(b,Vector2(NAN,0.)) and not support.request(b,Vector2(3,3)) and support.launches==0,"unmarked terrain rejects target without charge")
	for i in b.points.size():
		check(Nuclear.objective(b.points,b.point_masks,b.points[i],b.ranges.point)==i,"either side and unclaimed objectives legal")
	var first:Vector2=b.points[0]
	var outward:=Vector2.UP*float(b.ranges.point)
	check(Nuclear.objective(b.points,b.point_masks,first+outward,b.ranges.point)==0,"inclusive capture boundary")
	check(Nuclear.objective(b.points,b.point_masks,first+outward+Vector2.UP,b.ranges.point)<0,"past capture boundary")
	var unit=b.spawn(b.groups[1],2,Vector2(350,350))
	var gun:Dictionary=unit.model.weapons[0]
	var last:=1.
	var chance:=1.
	for i in b.points.size():
		b.time+=Nuclear.COOLDOWN
		check(support.request(b,b.points[i]),"live objective accepted")
		check(b.map.atomic_visibility==last,"no dust before detonation")
		b.time+=Nuclear.WARNING
		support.step(b)
		check(Nuclear.objective(b.points,b.point_masks,b.points[i],b.ranges.point)==-1,"destroyed objective cannot be struck again")
		check(b.map.atomic_visibility<last and b.map.atomic_visibility>=.5,"monotonic visibility with floor")
		last=b.map.atomic_visibility
		var frame:Dictionary=s._snapshot(false)
		var climate:Dictionary=frame.environment.climate
		check(is_equal_approx(climate.dust,1.-last) and is_equal_approx(b.environment.climate.vision*last,climate.vision),"client and simulation agree")
		var p:float=B.Weapons.hit_chance(b.map,unit,gun,unit.pos-Vector2(140,0),unit.pos,140.,.8)
		check(p<chance,"nuclear haze reduces direct fire chance")
		chance=p
	check(b.deathmatch and b.map.craters.size()==b.points.size() and not support.ready(b),"dust and craters persist through deathmatch")

func _init():
	settings()
	territory()
	vanguard()
	snow()
	dust()
	print("CITY RULES checks ",checks," failures ",failures)
	quit(int(failures>0))
