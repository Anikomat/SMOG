extends SceneTree
## Regression for debris which can predate the detonation or be generated
## by collapse, the fuel reaction queue and casualty recovery after it.
const Session=preload("res://sim/session.gd")
const Arena=preload("res://tests/arenas.gd")
const P:=Vector2(230,230)
var checks:=0
var failures:=0
func check(ok:bool,label:String):
	checks+=1
	if ok: return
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
	var data:=Arena.arena(5118,0)
	data.grid.fill(2)
	data.points[1]=[P.x,P.y,-1]
	data.environment={"objects":[{"kind":"tree","at":[230,230]},
		{"kind":"tree","at":[204,195]},{"kind":"house","at":[210,240]},
		{"kind":"service","variant":0,"at":[253,249]},
		{"kind":"tree","at":[353,310]}]}
	var s:=Session.new(data)
	var b:=s._battle
	b.pilot=[false,false]
	b.air.auto_enabled=false
	b.escalation.level=1
	var m:=b.map
	var env:=b.environment
	env.damage(0,999.,false)
	env.ignite(0)
	env.wreck(P+Vector2(6,12),2,1,0.,0.)
	env.wreck(P+Vector2(16,12),5,1,0.,0.)
	env.wreck(P+Vector2(22,2),18,0,0.,0.)
	env.wreck(P+Vector2(140,12),17,1,0.,0.)
	var survivor=unit(b,0,P+Vector2(130,10))
	var victim=unit(b,0,P+Vector2(10,3))
	unit(b,1,P+Vector2(-18,6))
	unit(b,17,P+Vector2(7,26))
	env.remains.record(b,victim,0,P,false)
	env.remains.record(b,survivor,0,P,false)
	env.flush(b)
	var before:=env.snapshot()
	check(env.hulks.size()==4 and env.remains.active.size()==2,"pre-existing wrecks and bodies")
	check(env.props.stage[0]==3 and env.props.stage[1]==0,"old and new tree")
	var elevation:=m.altitude(P)
	check(b.support.request(b,1,"nuclear",P),"red launch")
	for tick in b.strike.WARNING-1:
		b.time+=1
		if tick==1: check(b.support.request(b,0,"nuclear",P),"both sides commit before impact")
		env.time=b.time
		b.support.step(b)
	check(m.altitude(P)==elevation and env.props.cleared.is_empty(),"no premature deformation")
	b.time+=1
	env.time=b.time
	b.support.step(b)
	b.recover()
	env.flush(b)
	var after:=env.snapshot()
	check(before.craters.is_empty() and before.cleared.is_empty() and before.remains.rows.size()==2,"old frame remains intact")
	check(before.marks.hulks.size()==4 and before.stages[1]==0,"old wreck list and stages immutable")
	check(m.altitude(P)<elevation-19 and m.altitude(P+Vector2(51,0))>elevation,"bowl with raised lip")
	check(s.terrain.altitude(P)==elevation,"worker never edits UI")
	check(m.tiles[m.index(P)]==0 and m.cover_at(m.index(P))<.05,"canopy and trunk cover removed")
	check(m.debris[m.index(P)]<.05,"removed trunk stops impeding movement")
	check(m.routing_epoch>0,"route cache invalidated")
	check(after.craters.size()==1 and after.cleared.size()==4,"old trunk and new debris removed")
	for i in 4:
		check(after.cleared.has(i) and env.props.stage[i]==3,"prop "+str(i))
		env.restore(i)
		check(env.props.stage[i]==3,"no burned-out repair "+str(i))
	check(env.props.stage[4]==0,"distant tree unchanged")
	check(after.remains.rows.size()==1 and after.remains.rows[0].id==2,"only distant corpse remains with stable ID")
	var models:=[]
	for h in after.marks.hulks: models.append(h.model)
	models.sort()
	check(models==[1,2,17],"keep old armour, newly killed armour and distant truck")
	for fire in after.burning: check(P.distance_to(fire.p)>90.,"no fire in the cleared zone")
	for mark in after.marks.scars: check(P.distance_to(mark.p)>90.,"no residual scars from fuel reactions")
	b.time+=1
	env.step(b)
	env.wreck(P,5,0,.1,0.)
	env.flush(b)
	check(env.hulks.size()==4 and env.fires.size()>=1,"future losses can leave debris")
	check(not b.support.request(b,0,"nuclear",P),"cannot retarget")
	b.time=b.strike.due
	env.time=b.time
	b.support.step(b)
	b.recover()
	env.flush(b)
	check(m.craters.size()==2 and m.altitude(P)<elevation-38,"overlapping deformation")
	check(after.craters.size()==1 and after.relief.heights[m.index(P)]>m.heights[m.index(P)],"published relief immutable")
	check(env.hulks.size()==3,"cleanup on repeated strike")
	check(b.support.nukes[0].disabled!=b.support.nukes[1].disabled,"point disabled only once")
	print("CRATER checks ",checks," failures ",failures," old and new armour ",models)
	quit(int(failures>0))
