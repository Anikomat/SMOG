extends RefCounted
# Deterministic environment simulation. A single blast edits nearby bins,
# never every tree on the map. Decorative effects don't call the combat RNG.
const Squad=preload("res://sim/squad.gd")
const Terrain=preload("res://sim/terrain.gd")
const Props=preload("res://sim/field_objects.gd")
const Climate=preload("res://sim/climate.gd")
const SMOKE_SECONDS:=4.4
const Crater=preload("res://sim/crater.gd")
const MAX_SCARS:=640
const MAX_HULKS:=256
const MAX_FIRES:=96
const MAX_EVENTS:=256
const MARK_SOIL:=0
const MARK_PAVEMENT:=1
const MARK_SCORCH:=2
const MARK_WATER:=3
const MARK_DUST:=4
const MARK_SNOW:=5
const DIRECT:={"cannon":Vector2(4.9,28.),"missile":Vector2(4.2,22.),"rocket":Vector2(3.8,16.),"light":Vector2(2.6,10.),"auto":Vector2(1.9,6.)}

var map:Terrain
var climate:Climate
var props:Props
var rng:=RandomNumberGenerator.new()
var time:=0
var scars:={}
var hulks:={}
var remains:=preload("res://sim/fallen.gd").new()
var fires:={}
var runs:={}
var pits:={}
var fresh_pits:=PackedVector3Array()
var pit_tick:=-1
var dirty_cells:={}
var next_id:=0
var revision:=0
var fire_rev:=0
var topology:={}
var smoke_dirty:=false
var timeline:=[]
var reactions:=[]
var event_log:=[]
var fallen:=PackedInt32Array()
var total_losses:=0
var felled:=0
var impacts:=0
var last_front:=0
var clock_hour:=14.
var start_hour:=14.
var clock_rate:=0.
var allow_spread:=true
var scene_name:=""
var _draw_marks:={}
var _cached_rev:=-1
var _cached_soil:={}
var sight_cells:={}
var smoke_cells:=PackedInt32Array()
var _soil_dirty:=true
var _cached_props:={}
var _prop_rev:=-1
var _cached_flames:=[]
var _cached_fire_rev:=-1

func _init(terrain:Terrain,data:Dictionary,seed_value:int):
	map=terrain
	var cfg:Dictionary=data.get("environment",{})
	var source:Dictionary=data.get("landscape",{})
	scene_name=str(cfg.get("name",""))
	rng.seed=seed_value^0x45a167a
	climate=Climate.new(seed_value,str(cfg.get("climate",source.get("climate","temperate"))),cfg)
	start_hour=clampf(float(cfg.get("hour",14.)),0.,24.)
	clock_hour=start_hour
	clock_rate=clampf(float(cfg.get("clock_rate",3.)),0.,120.)
	allow_spread=bool(cfg.get("spread",true))
	props=Props.new(map,source,cfg)
	map.structures.setup(map,props)
	map.visibility=climate.vision*map.atomic_visibility
	for command in cfg.get("timeline",[]): schedule(command,0)
	run_queue()
	flush_cells()

func inside(p:Vector2) -> bool:
	return p.is_finite() and p.x>=0 and p.y>=0 and p.x<map.extent and p.y<map.extent

func mobility(cell:int,foot:bool,tracked:bool) -> float:
	var tile:=map.tiles[cell]
	return climate.speed(tile,foot,tracked)*(1.-map.debris[cell]*(.31 if foot else (.74 if tracked else 1.)))

func mark(p:Vector2,kind:int,size:float) -> float:
	# Fuel reactions triggered by a detonation are drained at the end of
	# the step. They must not stamp a smaller old-style crater over it.
	if not inside(p) or (not map.craters.is_empty() and Crater.swept(p,map.craters,time)): return 0.
	var cell:=map.index(p)
	if kind!=MARK_WATER and pits.has(cell):
		var old=scars[pits[cell]]
		if old.size_m>=size*.91 and old.born>=time-10: return 0.
		if old.size_m>size*1.7: return 0.
		scars.erase(pits[cell])
	if scars.size()>=MAX_SCARS:
		var key=scars.keys()[0]
		var k:int=scars[key].cell
		if pits.get(k,-1)==key:
			pits.erase(k)
			dirty_cells[k]=true
		scars.erase(key)
	next_id+=1
	scars[next_id]={"key":next_id,"p":p,"type":kind,"size_m":size,"born":time,"style":rng.randi_range(0,3),"cell":cell}
	if kind!=MARK_WATER:
		pits[cell]=next_id
		dirty_cells[cell]=true
	revision+=1
	# Ordinary impact pits remove objects whose centres lie inside the pit.
	# Nearby structures still use the normal blast damage calculation.
	if kind in [MARK_SOIL,MARK_PAVEMENT,MARK_SNOW]:
		var r:=size*Crater.PIT_RADIUS
		if pit_tick!=time:
			pit_tick=time
			fresh_pits.clear()
		fresh_pits.append(Vector3(p.x,p.y,r))
		clear_objects(p,r,false)
		clear_debris(p,r)
		return r
	return 0.

func just_excavated(p:Vector2,tick:int) -> bool:
	if pit_tick==tick:
		for c in fresh_pits:
			if p.distance_squared_to(Vector2(c.x,c.y))<=c.z*c.z: return true
	return not map.craters.is_empty() and Crater.swept(p,map.craters,tick)

func clear_occupants(b,center:Vector2,radius:float,team:int,effect:Dictionary,source=null):
	var r2:=radius*radius
	# Ground personnel inside the excavation are removed through the normal
	# casualty accounting path. Aircraft and their passengers remain airborne.
	for u in b.living:
		if u.hp<=0. or (u.aerial and u.altitude>3.): continue
		if u.people.foot:
			# Personnel in transport have stale walking positions. Check their
			# carrier before recover() can eject them into an empty crater.
			var carrier:Squad=u.ride.get_ref() if u.embarked() else null
			if carrier and carrier.aerial and carrier.altitude>3.: continue
			var erased_house:bool=u.garrison>=0 and props.cleared.has(u.garrison)
			for j in u.people.health.size():
				if u.people.health[j]<=0.: continue
				var p:Vector2=carrier.pos if carrier else (u.pos if u.garrison>=0 else u.people.pos[j])
				if erased_house or center.distance_squared_to(p)<=r2:
					b.weapons.damage(b,u,effect,source,center,u.model.hp*100.,j,Vector2.INF,team)
		elif center.distance_squared_to(u.pos)<=r2:
			b.weapons.damage(b,u,effect,source,center,u.model.hp*100.,-1,Vector2.INF,team)

func clear_objects(center:Vector2,radius:float,footprints:bool):
	# The largest authored footprint has a half-diagonal of about 91 units.
	for i in props.crater_nearby(center,radius+(91. if footprints else 0.)):
		if props.cleared.has(i): continue
		var distance:=props.distance(center,i) if footprints else center.distance_to(props.pos[i])
		if distance>radius: continue
		props.cleared[i]=true
		stop_fire(i)
		# Fixed scenery is indestructible to ordinary damage, but excavation
		# removes it too. Use the normal stage/structure lifecycle for blockers.
		if props.stage[i]<3: damage(i,props.full[i],false,true)
		props.revision+=1
		dirty_cells[props.cells[i]]=true
		sight_cells[props.cells[i]]=true

func clear_debris(center:Vector2,radius:float):
	var r2:=radius*radius
	for key in hulks.keys():
		if center.distance_squared_to(hulks[key].p)<=r2: remove_hulk(key)
	if not remains.active.is_empty(): remains.erase_area(center,radius)

func nuclear_crater(b,center:Vector2,core:float,edge:float,team:=-1):
	time=b.time
	var radius:=minf(core*Crater.CLEAR,edge)
	var r2:=radius*radius
	var changed:=map.excavate(Vector4(center.x,center.y,core,time))
	# Cumulative dust outlasts the local plume. A bounded curve keeps the
	# last survivors able to find one another after the objectives are gone.
	map.atomic_visibility=.50+.50*pow(.82,map.craters.size())
	map.visibility=climate.vision*map.atomic_visibility
	for k:int in changed:
		topology[k]=true
		dirty_cells[k]=true
	clear_objects(center,radius,true)
	clear_occupants(b,center,radius,team,preload("res://sim/nuclear_strike.gd").BLAST)
	b.quarters.flush(b,null,team)
	clear_debris(center,radius)
	for key in scars.keys():
		var scar:Dictionary=scars[key]
		if center.distance_squared_to(scar.p)>r2: continue
		if pits.get(scar.cell,-1)==key: pits.erase(scar.cell)
		dirty_cells[scar.cell]=true
		scars.erase(key)
	for key in fires.keys():
		if center.distance_squared_to(fires[key].p)<=r2: stop_fire(key)
	revision+=1
	var lo:=map.cell(center-Vector2.ONE*radius)
	var hi:=map.cell(center+Vector2.ONE*radius)
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			if center.distance_squared_to((Vector2(x,y)+Vector2.ONE*.5)*map.pitch)>r2: continue
			var k:=x+y*map.width
			if map.tiles[k] in [5,6]: continue
			props.stripped[k]=true
			sight_cells[k]=true
			dirty_cells[k]=true
			if map.tiles[k]!=0:
				map.tiles[k]=0
				topology[k]=true

func wreck(p:Vector2,model:int,team:int,yaw:float,turret:float,scale:=1.,era:=1,nato:=false):
	if not inside(p) or model in [0,6,7]: return
	# recover() materialises dead hulls *after* the explosion. Do not leave
	# a ring of freshly created trucks. Later combat here still leaves debris.
	if just_excavated(p,time): return
	var cell:=map.index(p)
	if map.tiles[cell]==5:
		mark(p,MARK_WATER,8.*scale)
		return
	if hulks.size()>=MAX_HULKS: remove_hulk(hulks.keys()[0])
	if not runs.has(cell): runs[cell]=[]
	# Prevent dozens of vehicles piling up in a single reinforcement gate.
	if runs[cell].size()>=3: remove_hulk(runs[cell][0])
	next_id+=1
	var id:=next_id
	var burn:=rng.randi_range(64,158)
	hulks[id]={"p":p,"model":model,"nato":nato,"team":team,"yaw":yaw,"turret":turret,"size_m":scale,
		"born":time,"cell":cell,"key":id,"era":clampi(era,0,2),"variant":rng.randi_range(0,3)}
	runs[cell].append(id)
	dirty_cells[cell]=true
	revision+=1
	mark(p,MARK_SCORCH,6.7*scale)
	start_fire(-id,p,1.28*scale,burn)

func remove_hulk(id:int):
	if not hulks.has(id): return
	var cell:int=hulks[id].cell
	runs[cell].erase(id)
	if runs[cell].is_empty(): runs.erase(cell)
	hulks.erase(id)
	stop_fire(-id)
	dirty_cells[cell]=true
	revision+=1

func flush_cells():
	if not dirty_cells.is_empty(): _soil_dirty=true
	for cell:int in dirty_cells:
		var state:=props.standing_cover(cell)
		var t:=map.ground_type[cell]
		if t in [2,3,6]: sight_cells[cell]=true
		if t in [2,3]:
			map.tiles[cell]=0 if state.y<.26 else t
			map.obscurity[cell]=clampi(roundi(4.*(1.-state.y)),0,4)
		if pits.has(cell) and t!=5:
			var hole:Dictionary=scars[pits[cell]]
			if hole.type!=MARK_SCORCH:
				state.x=maxf(state.x,minf(.53,hole.size_m*.052))
				state.z=maxf(state.z,minf(.27,hole.size_m*.026))
		if runs.has(cell):
			var n:int=runs[cell].size()
			state.z+=.32+n*.124
			state.x=maxf(state.x,.52)
		map.debris[cell]=clampf(state.z,0.,.78)
		map.shelter[cell]=state.x
	dirty_cells.clear()

func start_fire(key:int,p:Vector2,intensity:float,duration:int):
	if fires.has(key) or fires.size()>=MAX_FIRES or map.tiles[map.index(p)]==5: return
	fires[key]={"key":key,"p":p,"power":intensity,"born":time,"end":time+duration,"until":time+duration+48}
	smoke_dirty=true
	fire_rev+=1

func stop_fire(key:int):
	if not fires.erase(key): return
	smoke_dirty=true
	fire_rev+=1

func ignite(i:int):
	if i<0 or i>=props.kind.size() or props.cleared.has(i) or props.flags[i]&Props.FIXED or not (props.flags[i]&Props.COMBUSTIBLE): return
	var large:=props.kind[i]==Props.HOUSE or (props.flags[i]&Props.FUEL)!=0
	start_fire(i,props.pos[i],1.36 if large else .64,rng.randi_range(73,146) if large else rng.randi_range(42,75))

func burn():
	if fires.is_empty(): return
	for key:int in fires.keys():
		var fire:Dictionary=fires[key]
		if time>=fire.until:
			stop_fire(key)
			continue
		if time>=fire.end: continue
		if climate.rain+climate.snow>.3:
			# Replace records as a whole so published frames never mutate.
			fire=fire.duplicate()
			var cooling:=roundi(6.*climate.rain+3.*climate.snow)
			fire.end-=cooling
			fire.until-=cooling
			fires[key]=fire
			fire_rev+=1
		if key>=0 and props.stage[key]<3: damage(key,3.65*fire.power,false)
		if not allow_spread or time%15!=0 or climate.wet+climate.pack>.59: continue
		var wind:=climate.wind.normalized()
		if rng.randf()>.44*fire.power*(1.-climate.rain): continue
		var choice:=-1
		var best:=INF
		for j in props.nearby(fire.p,8.5):
			if props.stage[j]>=3 or fires.has(j) or not (props.flags[j]&Props.COMBUSTIBLE) or props.flags[j]&Props.FIXED: continue
			var d:Vector2=props.pos[j]-fire.p
			var cost:=d.length()-wind.dot(d)*.36
			if cost<best and cost<6.3:
				choice=j
				best=cost
		if choice>=0: ignite(choice)
	smoke_dirty=true

func update_smoke():
	if not smoke_dirty: return
	smoke_dirty=false
	smoke_cells=PackedInt32Array()
	if fires.is_empty():
		map.put_smoke(PackedByteArray())
		return
	var mask:=PackedByteArray()
	mask.resize(map.tiles.size())
	for fire in fires.values():
		var life:=clampf((fire.until-time)/48.,0.,1.)
		# Four samples along the wind, out to the local plume's cap.
		var seconds:=minf(SMOKE_SECONDS,(time-fire.born)*Squad.DT)
		var drift:Vector2=climate.wind*Climate.Pace.units(seconds)
		var last:=-1
		for j in 4:
			var p:Vector2=fire.p+drift*(j/3.)
			if not inside(p): continue
			var k:=map.index(p)
			if last==k: continue
			last=k
			var amount:=roundi((9.-j*1.5)*life*fire.power)
			if mask[k]==0 and amount>0: smoke_cells.append(k)
			mask[k]=mini(20,mask[k]+amount)
	map.put_smoke(mask,smoke_cells)

func change_span(i:int,destroyed:bool):
	for k in props.spans.get(i,[]):
		map.tiles[k]=5 if destroyed else 6
		dirty_cells[k]=true
		if destroyed:
			if pits.has(k):
				scars.erase(pits[k])
				pits.erase(k)
				dirty_cells[k]=true
				revision+=1
			if runs.has(k):
				for key in runs[k].duplicate(): remove_hulk(key)
		topology[k]=true

# A swept trunk test. Dense canopy alone never knocks down a tree.
# Feed the same stage, cover, visibility and event stream used by blast damage.
func cross_trees(u:Squad):
	if not u.moving or u.people.foot or u.aerial or u.hp<=0 or u.pos==u.prev or props.bins.is_empty(): return
	var half:float=u.prev.distance_to(u.pos)*.5
	var middle:Vector2=(u.pos+u.prev)*.5
	var radius:=1.14 if u.role==2 else .89
	var reach:=half+radius+.6
	if reach<Props.TRUNK_PAD-.01 and not props.trunk_cells[map.index(middle)]: return
	for i in props.nearby(middle,reach):
		if props.kind[i]!=Props.TREE or props.stage[i]==3 or props.flags[i]&Props.FIXED: continue
		var edge:=radius+clampf(props.sizes[i].x*.055,.12,.58)
		var p:=Geometry2D.get_closest_point_to_segment(props.pos[i],u.prev,u.pos)
		if props.pos[i].distance_squared_to(p)>edge*edge: continue
		damage(i,props.hp[i],false)
		felled+=1
		u.brush_until=time+(2 if u.tracked else 4)

func damage(i:int,energy:float,ignite_chance:=true,excavated:=false):
	if i<0 or i>=props.hp.size() or (not excavated and (props.flags[i]&Props.FIXED or props.cleared.has(i))) or props.hp[i]<=0. or energy<=0.: return
	props.hp[i]=maxf(0.,props.hp[i]-energy)
	var ratio:=props.hp[i]/props.full[i]
	var value:=3 if ratio<=0. else (2 if ratio<.40 else (1 if ratio<.79 else 0))
	if value==props.stage[i]: return
	props.set_stage(i,value,time)
	map.structures.set_closed(i,value<3)
	dirty_cells[props.cells[i]]=true
	if ignite_chance and value>=2 and rng.randf()<(1.-.67*climate.wet-.37*climate.pack)*(.45 if value==3 else .19):
		ignite(i)
	if value!=3: return
	total_losses+=1
	if props.kind[i]==Props.HOUSE: fallen.append(i)
	if props.kind[i]==Props.BRIDGE: change_span(i,true)
	if not excavated and props.flags[i]&Props.FUEL:
		ignite(i)
		reactions.append({"action":"impact","at":[props.pos[i].x,props.pos[i].y],"radius":11.,"energy":48.})
	if props.named.has(i) or props.links.has(i):
		event_log.append([time,props.named.get(i,i),"destroyed"])
		if event_log.size()>64: event_log.pop_front()
		for spec in props.links.get(i,[]): schedule(spec,time)

func restore(i:int):
	if i<0 or i>=props.kind.size() or props.cleared.has(i): return
	stop_fire(i)
	if props.kind[i]==Props.BRIDGE and props.stage[i]==3: change_span(i,false)
	props.hp[i]=props.full[i]
	props.set_stage(i,0,time)
	map.structures.set_closed(i,true)
	dirty_cells[props.cells[i]]=true

func strike(p:Vector2,radius:float,energy:float) -> float:
	if not inside(p) or radius<=0. or energy<=0.: return 0.
	impacts+=1
	var t:=map.tiles[map.index(p)]
	if t==5:
		mark(p,MARK_WATER,clampf(radius*.63,3.,14.))
		return 0.
	var kind:=MARK_PAVEMENT if t in [1,6] else (MARK_SNOW if climate.pack>.33 else MARK_SOIL)
	var hole:=0.
	if energy>=9.: hole=mark(p,kind,clampf(radius*.78,2.6,14.))
	# Footprint distance matters for long bridges and factory corners.
	var ids:=props.nearby(p,radius+9.*map.world_scale)
	# A factory wall can be farther than nine source units from its centre.
	# Use the same exact spatial index that stopped the projectile. Retain
	# the original order for existing candidates and for all small objects.
	if props.large_footprints:
		for j:int in map.structures.nearby(p,radius):
			if not ids.has(j): ids.append(j)
	for i:int in props.spans:
		if not ids.has(i): ids.append(i)
	for i in ids:
		if props.hp[i]<=0. or props.flags[i]&Props.FIXED: continue
		var d:=props.distance(p,i)
		if d>=radius: continue
		var loss:=energy*pow(1.-d/radius,1.34)
		if props.kind[i]==Props.BRIDGE: loss*=.57
		damage(i,loss)
	return hole

func impact(p:Vector2,w:Dictionary,b=null,team:=-1,source=null):
	var kind:String=w.kind
	if kind=="shell":
		var hole:=strike(p,clampf(float(w.blast)*.56,6.,24.),clampf(float(w.damage)*2.35,30.,119.))
		# Only a new ground impact excavates a hole. A direct hit on
		# armour retains the weapon's penetration and damage calculation.
		if b!=null and hole>0.:
			var blast:={"kind":"shell","indirect":true,"damage":1.,"vs":[1.,1.,1.,1.,1.,1.,1.],"support":w.get("support","shell")}
			clear_occupants(b,p,hole,team,blast,source)
	elif DIRECT.has(kind):
		var effect:Vector2=DIRECT[kind]
		strike(p,effect.x,effect.y)

# Scenario actions are data, not executable scripts. IDs address a single
# prop; a tag addresses a named collection. Delays are in simulated seconds.
func schedule(spec:Dictionary,base:int):
	if timeline.size()+reactions.size()>=MAX_EVENTS: return
	var tick:=base+roundi(maxf(0.,float(spec.get("after",0.)))*5.)
	if tick<=time:
		reactions.append(spec)
		return
	var j:=timeline.size()
	while j>0 and timeline[j-1][0]>tick: j-=1
	timeline.insert(j,[tick,spec])

func action(spec:Dictionary):
	var verb:=str(spec.get("action",""))
	match verb:
		"front":
			if climate.automatic: climate.set_front(str(spec.get("mode","clear")),float(spec.get("seconds",0.)))
		"weather":
			climate.automatic=false
			climate.set_front(str(spec.get("mode","clear")),float(spec.get("seconds",0.)))
		"impact","wreck":
			var v=spec.get("at",[])
			if v.size()!=2: return
			var p:=Vector2(v[0],v[1])
			if verb=="impact": strike(p,clampf(float(spec.get("radius",12.)),0.,120.),float(spec.get("energy",58.)))
			else:
				var yaw:=float(spec.get("heading",0.))
				wreck(p,clampi(int(spec.get("model",2)),0,23),clampi(int(spec.get("team",1)),0,1),yaw,float(spec.get("turret",yaw)),1.,int(spec.get("era",1)))
		_:
			var targets:Array=props.groups.get(str(spec.tag),[]) if spec.has("tag") else [props.lookup(spec.get("target",-1))]
			for i:int in targets:
				if i<0: continue
				match verb:
					"damage": damage(i,float(spec.get("amount",20.)))
					"destroy": damage(i,props.full[i])
					"ignite": ignite(i)
					"repair": restore(i)
					"extinguish": stop_fire(i)

func run_queue():
	while not timeline.is_empty() and timeline[0][0]<=time: reactions.append(timeline.pop_front()[1])
	var count:=0
	while not reactions.is_empty() and count<MAX_EVENTS:
		action(reactions.pop_front())
		count+=1
	if not reactions.is_empty():
		push_warning("Battlefield reaction limit reached")
		reactions.clear()

func flush(b):
	run_queue()
	flush_cells()
	update_smoke()
	map.visibility=climate.vision*map.atomic_visibility
	if topology.is_empty(): return
	b.front.refresh_routes(map,map.patch_routes(topology))
	topology.clear()
	for u in b.living:
		if u.aerial or u.embarked() or u.garrison>=0: continue
		u.retry=0
		if not u.swim:
			# Orders elsewhere continue without competing for the route budget.
			var from:Vector2=u.pos
			for k in range(u.waypoint,u.route.size()):
				if not map.traversable(from,u.route[k]):
					u.route.clear()
					u.next_plan=b.time
					break
				from=u.route[k]
			if map.tiles[map.index(u.pos)]==5:
				u.pos=map.dry(u.pos)
				u.before=u.pos
				u.prev=u.pos
			if u.people.foot:
				for j in u.people.pos.size():
					if map.tiles[map.index(u.people.pos[j])]!=5: continue
					u.people.pos[j]=map.dry(u.people.pos[j])
					u.people.prev[j]=u.people.pos[j]
					u.people.before[j]=u.people.pos[j]
	b.front.update(b)

func step(b):
	time=b.time
	climate.step(time)
	clock_hour=fposmod(start_hour+clock_rate*time/18000.,24.)
	if time%5==0:
		burn()
		if time%25==0: erode()
	flush(b)

func erode():
	# Expired water splashes and weathered impacts leave no gameplay cost.
	for key in scars.keys():
		var entry:Dictionary=scars[key]
		var age:=time-int(entry.born)
		if entry.type==MARK_WATER:
			if age<12: continue
		elif age<2200 or (climate.pack<.77 and climate.wet<.9): continue
		if pits.get(entry.cell,-1)==key:
			pits.erase(entry.cell)
			dirty_cells[entry.cell]=true
		scars.erase(key)
		revision+=1

func snapshot() -> Dictionary:
	if _soil_dirty:
		_cached_soil={"soil":map.tiles.duplicate(),"cover":map.shelter.duplicate(),"cost":map.debris.duplicate(),
			"cells":PackedInt32Array(sight_cells.keys()),"obscurity":map.obscurity.duplicate()}
		_soil_dirty=false
	if props.revision!=_prop_rev:
		_prop_rev=props.revision
		_cached_props={"changes":props.changes.duplicate(),"stages":props.stage.duplicate(),"at":props.changed_at.duplicate(),"cleared":props.cleared.duplicate()}
	if revision!=_cached_rev:
		_cached_rev=revision
		_draw_marks={"revision":revision,"scars":scars.values(),"hulks":hulks.values()}
	if fire_rev!=_cached_fire_rev:
		_cached_fire_rev=fire_rev
		_cached_flames=fires.values()
	var weather:=climate.snapshot()
	weather.vision=map.visibility
	weather.dust=1.-map.atomic_visibility
	return {"time":time,"craters":map.craters,"relief":map.relief,"cleared":_cached_props.cleared,"ground":_cached_soil,"smoke":map.smoke,"smoke_cells":smoke_cells,"climate":weather,"hour":clock_hour,"revision":props.revision,"changes":_cached_props.changes,
		"stages":_cached_props.stages,"at":_cached_props.at,"burning":_cached_flames,"marks":_draw_marks,"remains":remains.snapshot()}
