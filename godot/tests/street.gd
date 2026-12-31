extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Maps=preload("res://sim/map_catalog.gd")
const Fallen=preload("res://sim/fallen.gd")
const Props=preload("res://sim/field_objects.gd")
const Gear=preload("res://view/conditions.gd")
var checks:=0
var errors:=0
var varieties:={}
var inspected:=0
var residents:=0
var parked:=0
var large:=0
var reached:=0
var damages:=0

func check(state:bool,note:String):
	checks+=1
	if not state:
		errors+=1
		if errors<16: printerr("FAILED ",note)

func spawn(b:Battle,team:int,model:int,p:Vector2):
	var group=b.groups[team]
	group.size+=1
	group.roster.append(model)
	return b.spawn(group,model,p)

func examine(key:String):
	var data:=Maps.load_map(Maps.folder(key),true,false)
	check(not data.has("error"),key+" load")
	if data.has("error"): return
	var b:=Battle.new(7563,data)
	b.pilot=[false,false]
	b.air.auto_enabled=false
	var map=b.map
	var env=b.environment
	var props=env.props
	var scale:float=map.world_scale
	var heavy:=PackedInt32Array()
	var models:={}
	for j in props.kind.size():
		if props.kind[j]!=Props.HOUSE: continue
		var style:int=props.style[j]
		var pos:Vector2=props.pos[j]
		var dim:Vector3=props.sizes[j]
		inspected+=1
		varieties[style]=true
		models[style]=true
		var box:Rect2=map.structures.boxes[j]
		check(box.size.is_equal_approx(Vector2(dim.x,dim.y)),key+" collision dimensions")
		check(box.get_center().distance_to(pos)<.001,key+" center")
		if dim.x*dim.y<54.99*scale*scale: continue
		heavy.append(j)
		check(not map.passable(pos,pos,false,map.Structures.HULL),key+" vehicle cannot enter "+str(j))
		check(map.structures.first(pos-Vector2(1.,0.),pos+Vector2(1.,0.)).y>=0.,key+" walls block shots")
		check(b.quarters.destination(b,pos)==j,key+" intact room selectable "+str(j))
		var scout={"pos":pos+Vector2(16,0),"swim":false}
		var door:=Battle.Garrison.door(b,scout,j)
		check(door.is_finite() and not map.structures.contains(j,door),key+" passable door "+str([j,pos]))
		if door.is_finite(): reached+=1
	check(models.size()>=13,key+" distinct buildings")
	check(heavy.size()>=4,key+" large buildings")
	large+=heavy.size()
	var wrecks:=0
	var bodies:=0
	var street:Array=props.catalogue.street
	check(street.size()==data.landscape.street.size(),key+" street readback")
	for item in street:
		if item.kind<6: wrecks+=1
		else: bodies+=1
		var p:Vector2=item.p
		check(env.inside(p),key+" bounds")
		check(map.structures.first(p,p).y<0.,key+" outside structures "+str(p))
	check(wrecks>5 and bodies>5,key+" separate street populations")
	parked+=wrecks
	residents+=bodies
	for j in heavy:
		var p:Vector2=props.pos[j]
		var full:float=props.full[j]
		for step in 3:
			env.damage(j,full*[.25,.42,1.][step],false)
			check(props.stage[j]==step+1,key+" damage stage")
			check(map.structures.closed[j]==(step<2),key+" rubble passage")
		check(b.quarters.destination(b,p)<0,key+" uninhabitable ruin")
		check(map.structures.first(p,p).y<0.,key+" shell lane after collapse")
		damages+=1
	print(key," models ",models.size()," large ",heavy.size()," separate cars/bodies ",wrecks,"/",bodies)

func arena() -> Battle:
	var grid:=PackedByteArray()
	grid.resize(900)
	var elevation:=PackedInt32Array()
	elevation.resize(900)
	var b:=Battle.new(73,{"extent":240,"grid":grid,"elevation":elevation,"entries":[[[0,60],[0,132],[0,188]],[[240,60],[240,132],[240,188]]],"points":[[120,120,-1]],
		"environment":{"spread":false,"objects":[{"kind":"house","id":"works","variant":21,"at":[120,120],"size":[29,19,9]}]}})
	b.pilot=[false,false]
	b.map.budget=30
	return b

func impacts():
	var b:=arena()
	var u=spawn(b,0,0,Vector2(69,106))
	var tank=spawn(b,0,2,Vector2(50,80))
	var env=b.environment
	var ledger=env.remains
	var old:Dictionary=ledger.snapshot()
	var rng:int=b.rng.state
	var before:int=u.people.alive
	var p:Vector2=u.people.pos[0]
	u.people.hit(b,u,u.people.max_hp*.25,p,0)
	check(ledger.serial==0,"wounded soldier remains standing")
	u.people.hit(b,u,u.people.max_hp,p,0,p-Vector2(7.,0.),false)
	var snapshot:Dictionary=env.snapshot().remains
	check(old.rows.is_empty() and snapshot.rows.size()==1,"immutable across worker snapshots")
	check(snapshot.rows[0].p==p and snapshot.rows[0].direction==Vector2.RIGHT,"impact pose and bearing")
	check(u.people.alive==before-1 and u.hp>0.,"one member falls inside a surviving squad")
	u.people.hit(b,u,u.people.max_hp,p,0)
	check(ledger.serial==1 and b.rng.state==rng,"no duplicate or RNG consumption")
	u.people.replace_one(b,u)
	b.time+=1
	u.people.hit(b,u,u.people.max_hp*2.,u.people.pos[0],0,Vector2.INF,true)
	check(ledger.serial==2 and snapshot.rows.size()==1 and ledger.active[2].blast,"new life, independent fall")
	u.garrison=0
	u.people.hit(b,u,u.people.max_hp,u.people.pos[1],1)
	u.garrison=-1
	u.ride=weakref(tank)
	u.people.hit(b,u,u.people.max_hp,u.people.pos[2],2)
	u.ride=null
	var j:=b.map.index(u.people.pos[3])
	b.map.tiles[j]=5
	u.people.hit(b,u,u.people.max_hp,u.people.pos[3],3)
	b.map.tiles[j]=0
	check(ledger.serial==2,"no phantoms in an intact house, inside a carrier or in open water")
	tank.people.hit(b,tank,100000.,tank.pos)
	check(ledger.serial==2,"no driver spawned from hull death")
	var at=spawn(b,1,7,Vector2(165,154))
	var weapon:={"damage":10000.,"vs":[1.,1.,1.,1.,1.,1.],"indirect":false,"kind":"shell"}
	var members:int=at.people.alive
	for m in at.people.health.size():
		b.weapons.damage(b,at,weapon,null,at.people.pos[m]-Vector2.UP,1.,m)
	b.recover()
	check(not b.living.has(at) and ledger.serial==members+2,"full squad wiped once")
	check(ledger.active[3].team==1 and ledger.active[3].blast,"enemy blast recorded")
	for n in Fallen.LIMIT+10: ledger.record(b,u,0,Vector2.INF,false)
	check(ledger.active.size()==Fallen.LIMIT and ledger.snapshot().rows[0].id==ledger.serial-Fallen.LIMIT+1,"bounded stable FIFO")
	check(snapshot.rows.size()==1 and snapshot.rows[0].p==p,"old render frame survives wraparound")

func access():
	var b:=arena()
	var shell:=Vector2(134.84,129.39)
	var props=b.environment.props
	var initial:float=props.hp[0]
	b.environment.strike(shell,1.,5.)
	check(props.hp[0]<initial and props.pos[0].distance_to(shell)>16.,"blast catches distant corner")
	var old:float=props.hp[0]
	b.environment.strike(shell+Vector2(3.,0.),1.,5.)
	check(props.hp[0]==old,"far edge outside splash remains untouched")
	var u=spawn(b,0,0,Vector2(91,120))
	var v=spawn(b,0,2,Vector2(101,108))
	var g=b.groups[0]
	b.issue(g,b.MOVE,PackedVector2Array([Vector2(120,120)]))
	for n in 124:
		b.step()
		if u.garrison>=0: break
	check(u.garrison==0 and v.garrison<0,"enter large factory on foot")
	var rect:Rect2=b.map.structures.boxes[0]
	for j in u.people.pos.size():
		check(rect.has_point(u.people.pos[j]),"all members at windows")
	b.issue(g,b.MOVE,PackedVector2Array([Vector2(190,112)]))
	b.step()
	check(u.garrison<0 and not rect.has_point(u.pos),"leave through original gate")

func _init():
	for row in Maps.presets: examine(row.id)
	check(varieties.size()==Gear.BUILDINGS.size() and varieties.size()==27,"all models identified")
	impacts()
	access()
	print("DISTRICT totals ",inspected," roofs, ",large," large, ",reached," entries, ",damages," damage cycles, ",parked," cars, ",residents," civilian remains")
	print("STREET checks ",checks," failures ",errors)
	quit(int(errors>0))
