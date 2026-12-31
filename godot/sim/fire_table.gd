extends RefCounted
## Numeric view of the fire selector for large contact lists. The tables
## exist only during resolve(). The rules in weapons.gd still decide when
## to search, trace safety rays and commit ammunition, panels and damage.
const Geometry=preload("res://sim/fire_geometry.gd")
const Armour=preload("res://sim/armour.gd")
const Squad=preload("res://sim/squad.gd")
const GUN:=17
const MODEL:=7+4*GUN
const TARGET:=13
const MIN_CONTACTS:=18

var contacts:=[[],[]]
var records:=[PackedFloat64Array(),PackedFloat64Array()]
var catalog:=PackedFloat64Array()
var offsets:={}
var active:=false

# Ground vehicles can test several infantry contacts in one call. Keep
# these positions for one resolve phase only. A casualty or a topology
# change sends the affected contact back through the live search.
class Infantry:
	var rows:=PackedInt32Array()
	var points:=PackedVector2Array()
	var health:=PackedFloat32Array()
	var epoch:=-1
	func setup(list:Array,revision:int):
		epoch=revision
		rows.clear()
		rows.resize(3*list.size())
		points.clear()
		health.clear()
		for i in list.size():
			var v:Squad=list[i]
			if not v.people.foot or v.garrison>=0 or v.aerial or v.altitude>3. or v.people.health.size()<3: continue
			rows[3*i]=v.id
			rows[3*i+1]=points.size()
			rows[3*i+2]=v.people.health.size()
			points.append(v.pos)
			points.append_array(v.people.pos)
			health.append(0.)
			health.append_array(v.people.health)

var infantry:=[Infantry.new(),Infantry.new()]

func sight(b,grid,u:Squad,result:PackedFloat64Array,urgent:bool,cap:int) -> PackedInt32Array:
	var team:Infantry=infantry[1-u.team]
	var m=b.map
	var t=b.traffic
	if u.aerial or u.altitude>3. or not m.native or not t.native or not t._packed or t.stamp!=b.time or team.epoch!=m.routing_epoch or team.points.is_empty():
		return PackedInt32Array()
	var mask:=0
	var probes:=0
	for slot in grid.direct_slots:
		mask|=1<<slot
		probes+=int(result[1+slot*(1+2*cap)])
	if probes<4: return PackedInt32Array()
	var late:int=b.time/3 if not urgent and b.living.size()>160 else -1
	var query:=PackedFloat64Array([u.pos.x,u.pos.y,cap,u.id,u.team,u.gun_yaw,maxf(.001,u.model.ring_step),
		late,grid.CLOSE*grid.CLOSE,int(u.moving),Geometry.height(u),u.garrison,t.SAFETY_FAN,t.CELL,Geometry.Pace.METRES,mask,Geometry.INFANTRY_HEIGHT])
	var header:=query.size()
	query.resize(header+4*6)
	for slot in grid.direct_slots:
		var w:Dictionary=u.model.weapons[slot]
		var arc:=Geometry.arc_limits(u,w)
		var base:int=header+slot*6
		query[base]=w.min
		query[base+1]=w.range
		query[base+2]=w.cone
		query[base+3]=arc[0]
		query[base+4]=arc[1]
		query[base+5]=float(w.kind in Geometry.HEAVY)
	var s=m.structures
	return ClassDB.class_call_static(&"SmogKernel",&"ranked_aim",result,query,team.rows,team.points,team.health,
		t._grid,t.points,t.radii,t.floors,t._identity,t.seats,m.width,m.pitch,m.has_relief,m.planes,m.relief_area,m.tiles,m.obscurity,m.smoke,
		s.stride,s.BIN,s.rows,s.bounds_data,s.standing)

func prepare(b,grid):
	if not b.tactics or b.living.size()<MIN_CONTACTS*2: return
	for team in 2:
		if not grid.selection.enabled[1-team]: continue
		var cells:PackedInt32Array=grid.occupied[team].duplicate()
		cells.sort()
		var targets:Array=contacts[team]
		for k in cells: targets.append_array(grid.bins[team][k])
		if targets.size()<MIN_CONTACTS:
			targets.clear()
			continue
		active=true
		var data:=PackedFloat64Array()
		data.resize(TARGET*targets.size())
		for j in targets.size():
			var u:Squad=targets[j]
			var at:=TARGET*j
			offsets[u.id]=at
			var axis:=Vector2.from_angle(u.heading)
			data[at]=u.pos.x
			data[at+1]=u.pos.y
			data[at+2]=u.id
			data[at+3]=u.model.sku
			data[at+4]=u.role
			data[at+5]=u.protection
			data[at+6]=u.hp
			data[at+7]=panel(u)
			data[at+9]=u.altitude
			data[at+10]=axis.x
			data[at+11]=axis.y
			data[at+12]=float(u.aerial)
		records[team]=data
		infantry[team].setup(targets,b.map.routing_epoch)
	if active and catalog.is_empty(): build_catalog(b.data.units)

static func panel(u:Squad) -> float:
	return (11. if u.model.era==1 else 20.) if u.panels>0 else 0.

func build_catalog(models:Array):
	catalog.resize(MODEL*models.size())
	for m:Dictionary in models:
		var base:int=m.sku*MODEL
		catalog[base]=m.hp
		for j in 3: catalog[base+1+j]=m.armour[j]
		catalog[base+4]=m.weapons.size()
		catalog[base+5]=float(m.k!=0)
		catalog[base+6]=m.directRange
		for slot in m.weapons.size():
			var w:Dictionary=m.weapons[slot]
			var pos:int=base+7+GUN*slot
			catalog[pos]=w.min
			catalog[pos+1]=w.range
			catalog[pos+2]=0. if w.get("air_only",false) else w.damage
			catalog[pos+3]=w.get("pen",-1.)
			var chemical:bool=w.get("chemical",false)
			catalog[pos+4]=0. if chemical or w.kind=="shell" else Armour.EROSION[w.get("era",0)]
			catalog[pos+5]=(.17 if w.get("tandem",false) else 1.) if chemical else 0.
			catalog[pos+6]=0. if w.kind in ["rifle","mg","hmg","auto"] else .035
			catalog[pos+7]=float(w.anti_tank)
			catalog[pos+8]=float(Geometry.air_capable(w))
			for k in 7: catalog[pos+9+k]=w.vs[k]
			catalog[pos+16]=float(w.indirect)

func refresh(v:Squad):
	var pos:int=offsets.get(v.id,-1)
	if pos<0: return
	infantry[v.team].rows[(pos/TARGET)*3+2]=0
	records[v.team][pos+6]=v.hp
	records[v.team][pos+7]=panel(v)

func committed(v:Squad,expected:float):
	var pos:int=offsets.get(v.id,-1)
	if pos>=0: records[v.team][pos+8]=expected

func finish():
	active=false
	offsets.clear()
	for list:Array in contacts: list.clear()

func rank(grid,u:Squad,radius:float,pad:float,source:int,urgent:bool,tick:int,cap:int) -> PackedFloat64Array:
	var mask:=0
	for slot in grid.direct_slots: mask|=1<<slot
	var lock:=u.sight_id if not pad and u.sight_tick>=tick-1 else -1
	var w:PackedFloat32Array=grid.selection.weights
	var args:=PackedFloat64Array([u.pos.x,u.pos.y,u.model.sku,u.protection,pad,radius,u.at_rounds,
		u.aim,source,int(urgent),lock,u.gun_yaw,u.model.ring_step,mask,cap,grid.CLOSE*1.25,w[0],w[1],w[2],w[3],w[4]])
	return ClassDB.class_call_static(&"SmogKernel",&"rank_contacts",catalog,records[1-u.team],args)

func threats(grid,u:Squad,mask:int,distance:float) -> PackedFloat64Array:
	var axis:=Vector2.from_angle(u.heading)
	var args:=PackedFloat64Array([u.pos.x,u.pos.y,u.id,u.model.sku,u.role,u.protection,u.hp,panel(u),
		0.,u.altitude,axis.x,axis.y,0.,mask,grid.CELL,distance])
	return ClassDB.class_call_static(&"SmogKernel",&"threats",catalog,records[1-u.team],args)
