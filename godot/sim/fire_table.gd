extends RefCounted
## Numeric view of the fire selector for large contact lists. The tables
## exist only during resolve(). The rules in weapons.gd still decide when
## to search, trace safety rays and commit ammunition, panels and damage.
const Geometry=preload("res://sim/fire_geometry.gd")
const Armour=preload("res://sim/armour.gd")
const Squad=preload("res://sim/squad.gd")
const Terrain=preload("res://sim/terrain.gd")
const Traffic=preload("res://sim/traffic.gd")
const Ballistics=preload("res://sim/ballistics.gd")
const Stability=preload("res://sim/stability.gd")
const GUN:=17
const MODEL:=7+4*GUN
const TARGET:=13
const MIN_CONTACTS:=18

var contacts:=[[],[]]
var records:=[PackedFloat64Array(),PackedFloat64Array()]
var catalog:=PackedFloat64Array()
var offsets:={}
var active:=false

# Test a mix of hulls and individual infantry in a single call. Keep
# these positions for one resolve phase only. Damage refreshes the roster.
# Other invalidations and topology changes require a live search.
const CLEAR_HULL:=-3
const LIVE:=-2
const OCCLUDED:=-1
class TargetRows:
	var rows:=PackedInt32Array()
	var points:=PackedVector2Array()
	var history:=PackedVector2Array()
	var traits:=PackedFloat64Array()
	var health:=PackedFloat32Array()
	var epoch:=-1
	func setup(list:Array,revision:int):
		epoch=revision
		rows.clear()
		rows.resize(3*list.size())
		points.clear()
		history.clear()
		traits.resize(2*list.size())
		health.clear()
		for i in list.size():
			var v:Squad=list[i]
			if v.garrison>=0 or v.aerial or v.altitude>3. or v.embarked(): continue
			if v.people.foot and v.people.health.size()<3: continue
			rows[3*i]=v.id
			rows[3*i+1]=points.size()
			points.append(v.pos)
			history.append(v.prev)
			traits[2*i]=v.model.step_speed
			traits[2*i+1]=(.61 if v.people.foot else .88) if v.prone and not v.moving else 1.
			if v.people.foot:
				rows[3*i+2]=v.people.health.size()
				points.append_array(v.people.pos)
				history.append_array(v.people.prev)
				health.append(0.)
				health.append_array(v.people.health)
			else:
				# A negative count stores the sight height in centimetres.
				# Zero always means that the contact requires a live check.
				rows[3*i+2]=-roundi(Geometry.height(v)*100.)
				health.append(1.)

var aim_rows:=[TargetRows.new(),TargetRows.new()]
var kits:={}
var mounts:={}
var combined:=ClassDB.class_exists(&"SmogKernel") and ClassDB.class_has_method(&"SmogKernel",&"acquire")
var loadouts:={}
var personal:={}
var orders:=ClassDB.class_exists(&"SmogKernel") and ClassDB.class_has_method(&"SmogKernel",&"squad_orders")

static func fire_data(u:Squad) -> PackedFloat64Array:
	var data:=PackedFloat64Array([u.model.step_speed])
	for w:Dictionary in u.model.weapons:
		data.append_array(PackedFloat64Array([w.damage,w.range,w.accuracy,int(w.kind=="missile"),
			int(w.mount==Stability.HAND),int(w.anti_tank),Ballistics.PROFILE[w.kind][1],w.sensitivity.x,w.sensitivity.y]))
	data.resize(1+4*9)
	return data

# Both native sight queries use the same six values per weapon. Cache
# only catalogue fields. Ammunition and orientation belong to each query.
static func gun_rows(u:Squad,row:PackedFloat64Array) -> PackedFloat64Array:
	var base:=row.size()
	row.resize(base+4*6)
	for slot in u.model.weapons.size():
		var w:Dictionary=u.model.weapons[slot]
		if w.indirect or w.get("air_only",false): continue
		var arc:=Geometry.arc_limits(u,w)
		var at:int=base+slot*6
		row[at]=w.min
		row[at+1]=w.range
		row[at+2]=w.cone
		row[at+3]=arc[0]
		row[at+4]=arc[1]
		row[at+5]=float(w.kind in Geometry.HEAVY)
	return row

# The rank query occupies the first 21 doubles. Keep static gun data and
# two kit slots per soldier next to it, so rays can use the ranking directly.
# A battle owns its model catalogue. No pose, damage or ammo is cached.
enum Query {
	X, Y, SKU, PROTECTION, PAD, RADIUS, ROUNDS, AIM, SOURCE, URGENT, LOCK,
	YAW, TURN, MASK, CAP, CLOSE, THREAT, WOUND, SLEW, STICK, ASSIST,
	TICK, SHOOTER, TEAM, MOVING, HEIGHT, ROOM, LATE, FAN, CELL, SCALE,
	FOOT_HEIGHT, HULL_STEP, AMMO, CLOSE_SQ, COST
}

static func loadout(u:Squad,close:float) -> PackedFloat64Array:
	var row:=PackedFloat64Array()
	row.resize(Query.COST+4)
	row[Query.SKU]=u.model.sku
	row[Query.TURN]=u.model.ring_step
	row[Query.CLOSE]=close*1.25
	row[Query.FAN]=Traffic.SAFETY_FAN
	row[Query.CELL]=Traffic.CELL
	row[Query.SCALE]=Geometry.Pace.METRES
	row[Query.FOOT_HEIGHT]=Geometry.INFANTRY_HEIGHT
	row[Query.HULL_STEP]=u.model.hull_step
	row[Query.CLOSE_SQ]=close*close
	for slot in u.model.weapons.size():
		var w:Dictionary=u.model.weapons[slot]
		row[Query.COST+slot]=-1. if w.indirect or w.get("air_only",false) else w.cost
	row=gun_rows(u,row)
	if u.people.foot:
		for kit:Array in u.model.kits:
			row.append(kit[0])
			row.append(kit[1] if kit.size()>1 else -1)
	return row

func acquire(b,u:Squad,w:PackedFloat32Array,radius:float,pad:float,source:int,urgent:bool,cap:int,close:float) -> PackedFloat64Array:
	var team:TargetRows=aim_rows[1-u.team]
	var m:Terrain=b.map
	var t:Traffic=b.traffic
	if u.aerial or u.altitude>3. or not m.native or not t.native or not t._packed or t.stamp!=b.time or team.epoch!=m.routing_epoch or team.points.is_empty():
		return PackedFloat64Array()
	if pad>0. and u.people.pos.size()>32: return PackedFloat64Array()
	var sku:int=u.model.sku
	if not loadouts.has(sku): loadouts[sku]=loadout(u,close)
	var args:PackedFloat64Array=loadouts[sku].duplicate()
	var tick:int=b.time
	args[Query.X]=u.pos.x
	args[Query.Y]=u.pos.y
	args[Query.PROTECTION]=u.protection
	args[Query.PAD]=pad
	args[Query.RADIUS]=radius
	args[Query.ROUNDS]=u.at_rounds
	args[Query.AIM]=u.aim
	args[Query.SOURCE]=source
	args[Query.URGENT]=int(urgent)
	args[Query.LOCK]=u.sight_id if not pad and u.sight_tick>=tick-1 else -1
	args[Query.YAW]=u.gun_yaw
	args[Query.CAP]=cap
	for i in 5: args[Query.THREAT+i]=w[i]
	args[Query.TICK]=tick
	args[Query.SHOOTER]=u.id
	args[Query.TEAM]=u.team
	args[Query.MOVING]=int(u.moving)
	args[Query.HEIGHT]=Geometry.height(u)
	args[Query.ROOM]=u.garrison
	args[Query.LATE]=tick/3 if not urgent and b.living.size()>160 else -1
	args[Query.AMMO]=u.ammo
	var p:=u.people
	var s:=m.structures
	if orders and pad>0.:
		if not personal.has(sku): personal[sku]=fire_data(u)
		return ClassDB.class_call_static(&"SmogKernel",&"squad_orders",catalog,records[1-u.team],args,team.rows,team.points,team.health,
			p.pos,p.old_face,p.reload_at,p.health,t._grid,t.points,t.radii,t.floors,t._identity,t.seats,
			m.width,m.pitch,m.has_relief,m.planes,m.relief_area,m.tiles,m.obscurity,m.smoke,s.stride,s.BIN,s.rows,s.bounds_data,s.standing,
			p.prev,p.before,team.history,team.traits,m.shelter,m.atomic_visibility,personal[sku])
	return ClassDB.class_call_static(&"SmogKernel",&"acquire",catalog,records[1-u.team],args,team.rows,team.points,team.health,
		p.pos,p.old_face,p.reload_at,p.health,t._grid,t.points,t.radii,t.floors,t._identity,t.seats,
		m.width,m.pitch,m.has_relief,m.planes,m.relief_area,m.tiles,m.obscurity,m.smoke,s.stride,s.BIN,s.rows,s.bounds_data,s.standing)

# The model supplies the four gun records and two slots per shooter.
# Fill in the first six fields for this squad without mutating its template.
func volley(b,u:Squad,result:PackedFloat64Array) -> PackedInt32Array:
	var team:TargetRows=aim_rows[1-u.team]
	var m:Terrain=b.map
	var t:Traffic=b.traffic
	if not m.native or not t.native or not t._packed or t.stamp!=b.time or team.epoch!=m.routing_epoch or team.points.is_empty():
		return PackedInt32Array()
	if not kits.has(u.model.sku):
		var row:=gun_rows(u,PackedFloat64Array([0.,0.,0.,0.,0.,0.,t.SAFETY_FAN,t.CELL,Geometry.Pace.METRES,Geometry.INFANTRY_HEIGHT,u.model.hull_step]))
		for loadout:Array in u.model.kits:
			row.append(loadout[0])
			row.append(loadout[1] if loadout.size()>1 else -1)
		kits[u.model.sku]=row
	var query:PackedFloat64Array=kits[u.model.sku].duplicate()
	query[0]=b.time
	query[1]=u.id
	query[2]=u.team
	query[3]=int(u.moving)
	query[4]=Geometry.height(u)
	query[5]=u.garrison
	var p:=u.people
	var s:=m.structures
	return ClassDB.class_call_static(&"SmogKernel",&"volley_aim",result,query,team.rows,team.points,team.health,
		p.pos,p.old_face,p.reload_at,p.health,t._grid,t.points,t.radii,t.floors,t._identity,t.seats,
		m.width,m.pitch,m.has_relief,m.planes,m.relief_area,m.tiles,m.obscurity,m.smoke,s.stride,s.BIN,s.rows,s.bounds_data,s.standing)

func sight(b,grid,u:Squad,result:PackedFloat64Array,urgent:bool,cap:int) -> PackedInt32Array:
	var team:TargetRows=aim_rows[1-u.team]
	var m:Terrain=b.map
	var t:Traffic=b.traffic
	if u.aerial or u.altitude>3. or not m.native or not t.native or not t._packed or t.stamp!=b.time or team.epoch!=m.routing_epoch or team.points.is_empty():
		return PackedInt32Array()
	var mask:=0
	var probes:=0
	for slot in grid.direct_slots:
		mask|=1<<slot
		probes+=int(result[1+slot*(1+2*cap)])
	if probes<4: return PackedInt32Array()
	var sku:int=u.model.sku
	if not mounts.has(sku):
		mounts[sku]=gun_rows(u,PackedFloat64Array([0.,0.,0.,0.,0.,0.,maxf(.001,u.model.ring_step),
			0.,grid.CLOSE*grid.CLOSE,0.,0.,0.,t.SAFETY_FAN,t.CELL,Geometry.Pace.METRES,0.,Geometry.INFANTRY_HEIGHT]))
	var query:PackedFloat64Array=mounts[sku].duplicate()
	query[0]=u.pos.x
	query[1]=u.pos.y
	query[2]=cap
	query[3]=u.id
	query[4]=u.team
	query[5]=u.gun_yaw
	query[7]=b.time/3 if not urgent and b.living.size()>160 else -1
	query[9]=int(u.moving)
	query[10]=Geometry.height(u)
	query[11]=u.garrison
	query[15]=mask
	var s:=m.structures
	return ClassDB.class_call_static(&"SmogKernel",&"ranked_sight",result,query,team.rows,team.points,team.health,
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
		aim_rows[team].setup(targets,b.map.routing_epoch)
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

# Defilade can change the target silhouette between two shooters.
func posture(v:Squad):
	var at:int=offsets.get(v.id,-1)
	if at<0: return
	var team:TargetRows=aim_rows[v.team]
	team.traits[2*(at/TARGET)+1]=(.61 if v.people.foot else .88) if v.prone and not v.moving else 1.

func refresh(v:Squad,damage_only:=false):
	var pos:int=offsets.get(v.id,-1)
	if pos<0: return
	var team:TargetRows=aim_rows[v.team]
	var row:int=(pos/TARGET)*3
	if not damage_only:
		records[v.team][pos]=v.pos.x
		records[v.team][pos+1]=v.pos.y
	if not damage_only or v.hp<=0.:
		team.rows[row+2]=0
	elif team.rows[row+2]>0:
		# Damage changes the live seats without moving the squad. Keep
		# later shooters on the updated roster in the same firing phase.
		var offset:=team.rows[row+1]+1
		for j in team.rows[row+2]: team.health[offset+j]=v.people.health[j]
	records[v.team][pos+6]=v.hp
	records[v.team][pos+7]=panel(v)

func committed(v:Squad,expected:float):
	var pos:int=offsets.get(v.id,-1)
	if pos>=0: records[v.team][pos+8]=expected

func finish():
	active=false
	offsets.clear()
	for list:Array in contacts: list.clear()

func rank(w:PackedFloat32Array,u:Squad,radius:float,pad:float,source:int,urgent:bool,tick:int,cap:int,mask:int,close:float) -> PackedFloat64Array:
	var lock:=u.sight_id if not pad and u.sight_tick>=tick-1 else -1
	var args:=PackedFloat64Array([u.pos.x,u.pos.y,u.model.sku,u.protection,pad,radius,u.at_rounds,
		u.aim,source,int(urgent),lock,u.gun_yaw,u.model.ring_step,mask,cap,close,w[0],w[1],w[2],w[3],w[4]])
	return ClassDB.class_call_static(&"SmogKernel",&"rank_contacts",catalog,records[1-u.team],args)

func threats(grid,u:Squad,mask:int,distance:float) -> PackedFloat64Array:
	var axis:=Vector2.from_angle(u.heading)
	var args:=PackedFloat64Array([u.pos.x,u.pos.y,u.id,u.model.sku,u.role,u.protection,u.hp,panel(u),
		0.,u.altitude,axis.x,axis.y,0.,mask,grid.CELL,distance])
	return ClassDB.class_call_static(&"SmogKernel",&"threats",catalog,records[1-u.team],args)
