extends SceneTree
const Session=preload("res://sim/session.gd")
const Arena=preload("res://tests/arenas.gd")
const P:=Vector2(230,230)
var checks:=0
var failures:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func unit(b,sku:int,p:Vector2):
	var g=b.groups[1]
	g.size+=1
	g.roster.append(sku)
	g.feed=false
	g.replenish=false
	return b.spawn(g,sku,p)

func _init():
	var data:=Arena.arena(527,0)
	data.grid.fill(0)
	# A bridge deck over water, intersecting the nuclear excavation at its end.
	for x in range(35,40): data.grid[x+28*48]=6
	data.environment={"objects":[
		{"kind":"tree","at":[120,120]},
		{"kind":"rock","at":[122,120]},
		{"kind":"house","at":[128,120],"size":[12,8,5]},
		{"kind":"house","at":[230,230]},
		{"kind":"bridge","at":[300,230],"size":[32,10,3]},
		{"kind":"rock","at":[233,230]},
		{"kind":"tree","at":[350,230]}]}
	var s:=Session.new(data)
	var b=s._battle
	b.pilot=[false,false]
	b.air.auto_enabled=false
	var env=b.environment
	var m=b.map
	var old=unit(b,0,Vector2(120,120))
	old.people.pos[0]=Vector2(120,120)
	env.remains.record(b,old,0,Vector2.ZERO,false)
	env.wreck(Vector2(121,120),5,1,0.,0.)
	env.wreck(Vector2(140,120),5,1,0.,0.)
	env.mark(Vector2(120,120),env.MARK_SOIL,10.)
	check(env.props.cleared.has(0) and env.props.cleared.has(1),"ordinary pit removes trees and fixed rocks")
	check(not env.props.cleared.has(2) and env.props.stage[2]==0,"nearby building survives ordinary pit")
	check(env.hulks.size()==1 and env.remains.active.is_empty(),"ordinary pit removes nearby wreck and body")
	check(old.hp>0.,"a visual mark alone does not apply weapon damage")
	env.wreck(Vector2(121,120),5,1,0.,0.)
	check(env.hulks.size()==1,"ordinary pit suppresses delayed wreck creation")
	var direct=unit(b,2,Vector2(65,80))
	var next=unit(b,2,Vector2(76,80))
	b.weapons.impact(b,direct.pos,1,preload("res://sim/offmap_artillery.gd").HE)
	check(direct.hp<=0. and next.hp>0.,"only armour inside a shell pit is excavated")
	b.recover()
	check(env.hulks.size()==1,"shell pit stays clear after casualty recovery")
	env.restore(0)
	check(env.props.stage[0]==3,"excavated scenery cannot be repaired")
	var ground=unit(b,0,P)
	var occupant=unit(b,0,P)
	occupant.house_goal=3
	occupant.house_gate=P+Vector2(5,0)
	b.quarters.claims[3]=weakref(occupant)
	b.quarters.enter(b,occupant)
	var distant=unit(b,1,Vector2(310,230))
	var airborne=unit(b,17,P)
	airborne.aerial=true
	airborne.altitude=100.
	var carrier=unit(b,5,P+Vector2(8,0))
	var passenger=unit(b,0,Vector2(366,230))
	passenger.ride=weakref(carrier)
	carrier.rider=weakref(passenger)
	var flyer=unit(b,0,P)
	flyer.ride=weakref(airborne)
	airborne.rider=weakref(flyer)
	var inside_wrecks:int=env.hulks.size()
	env.wreck(P,5,1,0.,0.)
	check(inside_wrecks+1==env.hulks.size(),"armored wreck exists before excavation")
	check(m.structures.first(P,P).y==3,"house blocks before excavation")
	# Direct excavation isolates clearing from the preceding damage wave.
	env.nuclear_crater(b,P,40.,80.)
	env.flush(b)
	b.recover()
	check(ground.hp<=0. and distant.hp>0. and airborne.hp>0.,"only ground units in excavation removed")
	check(passenger.hp<=0. and carrier.hp<=0. and flyer.hp>0.,"embarked personnel use the vehicle's location and altitude")
	check(occupant.hp<=0. and not b.quarters.claims.has(3),"garrison cleared and claim released")
	check(env.props.cleared.has(3) and env.props.cleared.has(4) and env.props.cleared.has(5),"house, intersecting bridge and rock removed")
	check(not env.props.cleared.has(6),"distant tree preserved")
	check(m.structures.first(P,P).y<0.,"removed house no longer blocks paths and sight")
	check(env.props.stage[4]==3,"bridge destroyed through span lifecycle")
	check(env.hulks.size()==1,"armored wreck and newly dead ground units leave no hull")
	env.wreck(P,5,1,0.,0.)
	check(env.hulks.size()==1,"same-tick wreck suppressed")
	print("CRATER CLEAR checks ",checks," failures ",failures)
	quit(int(failures>0))
