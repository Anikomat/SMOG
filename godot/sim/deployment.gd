extends RefCounted
# Two jointly trained scorers. Candidates are generated from the real catalogue;
# only legal purchases reach the network. No hidden enemy or opponent funds.
const Scorer=preload("res://sim/command_policy.gd")
const PATH:="res://assets/deployment.json"
const CORE:=[[0,0,0,0,0,0],[6,6,0,0,7,6],[0,7,7,8,6,8],[1,1,1,0,0,0],[8,8,8,3,0,0],
	[9,9,6,6,10,9],[1,2,2,1,10,2],[11,11,9,2,1,11],[3,3,13,12,8,3],[10,10,8,0,0,8]]
const SUPPORT:=[[0,0,0,0,3,5],[6,7,7,8,3,5],[1,0,8,0,12,16],[2,1,10,2,13,16],
	[8,3,3,13,12,17],[0,12,14,14,8,17],[8,12,4,15,1,5],[1,0,3,4,8,5],[6,6,0,10,9,16]]
const NAMES:=["步兵","突击","反装甲","机步","摩步","重机步","装甲","重装","侦察","轻装"]
const WINGS:=["步兵","反坦克","机步","装甲","侦察","轻炮","重炮","炮援","突击"]
var dispatch:=Scorer.new()
var mix:=Scorer.new()
const Formation=preload("res://sim/formation_policy.gd")
var formation:=Formation.new()
var passed:=[0,0]
var purchases:=[0,0]
var expanded:=[0,0]
var waited:=[0,0]
var spend:=[0,0]
var gates:=[[0,0,0],[0,0,0]]
var log_actions:=false
var events:=[]

func load_model(path:=PATH) -> bool:
	if not FileAccess.file_exists(path): return false
	var model=JSON.parse_string(FileAccess.get_file_as_string(path))
	return model is Dictionary and model.get("schema")=="mobilization1" and dispatch.load_layers(model.get("dispatch")) and mix.load_layers(model.get("mix"))

# Estimate possible long-range fire between public entrances from the
# terrain alone. Sample the full width of our gate and three depths of
# the opposite approach. Large maps lie beyond heavy direct-fire range.
static func open_lines(b,s:int,entry:Vector2) -> int:
	var reach:float=maxf(b.data.units[2].directRange,b.data.units[7].directRange)
	if b.map.extent-290.>=reach: return 0
	var axis:=Vector2.RIGHT if s==0 else Vector2.LEFT
	var count:=0
	for e in b.data.entries[1-s]:
		var opposite:=Vector2(e[0],e[1])
		for y in [-55.,0.,55.]:
			for depth in [20.,70.,125.]:
				var start:Vector2=entry+axis*depth+Vector2(0.,y)
				if start!=start.clampf(1.,b.map.extent-1.): continue
				for step in [35.,100.,165.]:
					var far:Vector2=opposite-axis*step
					if far!=far.clampf(1.,b.map.extent-1.): continue
					if start.distance_squared_to(far)<=reach*reach and b.map.clear(start,far,true):
						count+=1
	return count

# Sample the deployment strip, using the same observations for training
# and live play. Reports contain only contacts known to the acting team.
static func departure(b,s:int,entry:Vector2,reports:Array) -> PackedFloat32Array:
	var axis:=Vector2.RIGHT if s==0 else Vector2.LEFT
	var shelter:=0
	var houses:=0
	var blocked:=0
	var water:=0
	for lateral in [-45.,0.,45.]:
		for depth in [15.,62.,108.,145.]:
			var p:Vector2=entry+axis*depth+Vector2(0,lateral)
			if p!=p.clampf(1.,b.map.extent-1.): continue
			if b.map.tiles[b.map.index(p)]==5:
				water+=1
				continue
			if b.map.sheltered(p): shelter+=1
			if not b.map.passable(p,p+axis*20.,false,b.Terrain.Structures.HULL): blocked+=1
			for h:int in b.map.structures.nearby(p,35.):
				if b.quarters.suitable(b,h) and b.environment.props.pos[h].distance_squared_to(p)<35.*35.:
					houses+=1
					break
	var attack:=0.
	for p:Vector2 in reports:
		var d:=entry.distance_to(p)
		if d<330. and b.map.clear(entry+axis*15.,p,true): attack=maxf(attack,1.-d/330.)
	return PackedFloat32Array([shelter/12.,houses/12.,blocked/12.,water/12.,
		minf(1.,open_lines(b,s,entry)/18.),attack])

func decide(b,s:int,empty,ai:=false):
	var account:=s+2 if ai else s
	var funds:float=b.money[account]
	var plan:Dictionary=b.economy.current(b,s)
	var learned:=not plan.is_empty()
	var support_floor:int=b.cost(b.economy.cheapest(SUPPORT[0]) if learned else SUPPORT[0])
	var minimum:int=b.cost(b.economy.cheapest(CORE[0]) if learned else CORE[0])+support_floor
	var modern:bool=formation.modes[s]!=Formation.LEGACY
	if modern:
		formation.prepare(b)
		minimum=formation.min_price
	if funds<minimum: return
	var due:=0.
	var load_by_gate:=[0,0,0]
	var eligible:=[null,null,null]
	var roles:=[0,0,0,0,0,0]
	var groups:=0
	var total:=0
	var stock:=0
	var trapped:=0
	var contact:=0
	var lanes:=[]
	for entry in b.data.entries[s]: lanes.append(Vector2(entry[0],entry[1]))
	for g in b.groups:
		if g.account!=account or not g.alive or g.disbanding or g.size==0: continue
		groups+=1
		if g.replenish: due+=b.Reinforcements.debt(b,g)
		var gate:int=lanes.find(g.entry)
		if gate>=0:
			load_by_gate[gate]+=g.units.size()+g.arrivals.size()
			if g.size+Formation.SIZE<=Formation.Group.LIMIT and not g.cut and not g.retreat and g.arrivals.size()<=2 and not g.units.is_empty():
				if eligible[gate]==null or g.size>eligible[gate].size:
					eligible[gate]=g
		for ticket in g.arrivals:
			roles[b.data.units[ticket.sku].k]+=1
			total+=1
		for u in g.units:
			if g.replenish: due+=b.Rotation.quote(b,u)
			roles[u.model.k]+=1
			total+=1
			if u.isolated: trapped+=1
			if u.engaged_until>=b.time: contact+=1
			if u.ammo_level()<30: stock+=1
	# Reserve up to one service window. Never strand a side with no army.
	var reserve:=mini(int(plan.get("service",120)),ceili(due)) if total else 0
	# Share the service floor with an affordable air request. Keep the
	# service feature on the same scale as the land checkpoint.
	var budget:=floori(funds)-maxi(reserve,b.air.director.reserve(b,s))
	if budget<minimum: return
	if learned and b.economy.hold(s,budget,minimum,total): return
	var pos:=[[],[],[]]
	var foe_roles:=[0,0,0,0,0,0]
	var seen:=0
	for u in b.living:
		if u.team==s or u.seen<b.time or u.hp<=0 or u.embarked(): continue
		seen+=1
		foe_roles[u.model.k]+=1
		for j in lanes.size():
			if absf(u.pos.y-lanes[j].y)<b.map.extent*.22: pos[j].append(u.pos)
	var balance:=float(b.owner.count(1-s)-b.owner.count(s))/maxi(1,b.points.size())
	var ready:=minf(1.,budget/900.)
	var urgency:=minf(1.,total/(4.*Formation.SIZE))
	var risk:=float(trapped)/maxi(1,total)
	var features:=[]
	var choices:=[]
	var lanes_bias:=PackedFloat32Array()
	var terrain:=[]
	terrain.resize(lanes.size())
	for j in lanes.size():
		var entry:Vector2=lanes[j]
		if not b.front.linked[s][b.front.cell(entry)]: continue
		var closest:=1.
		var need:=0.
		var danger:=0.
		var cover:=0.
		for i in b.points.size():
			if not b.point_masks[i]: continue
			var p:Vector2=b.points[i]
			if b.owner[i]==s: continue
			var d:float=entry.distance_to(p)/b.map.extent
			closest=minf(closest,d)
			if absf(entry.y-p.y)<b.map.extent*.22: need+=.35 if b.owner[i]==1-s else .23
		for p in pos[j]: danger=maxf(danger,1.-entry.distance_to(p)/b.map.extent)
		for i in range(1,9):
			var q:Vector2=entry.lerp(Vector2(b.map.extent*.5,entry.y),i*.125)
			if b.map.tiles[b.map.index(q)] in [2,3,4,5]: cover+=.125
		# Keep two independent maneuver groups. On a return to a staffed
		# gate, finish a ready half-group before opening another column.
		terrain[j]=departure(b,s,entry,pos[j])
		var bias:float=b.infantry.entry(terrain[j])
		for add in 2:
			if not add and groups>=2 and eligible[j]!=null: continue
			var g=eligible[j] if add else null
			if add and g==null: continue
			var crowd:=minf(1.,load_by_gate[j]/(3.*Formation.SIZE))
			features.append(PackedFloat32Array([0,ready,urgency,minf(1.,reserve/120.),balance,risk,b.heat,b.income/3.,
				closest,minf(1.,need),danger,cover,crowd,add,float(g.joined_ratio()) if g else 0.,
				float(contact)/maxi(1,total),float(stock)/maxi(1,total),minf(1.,pos[j].size()/8.),0.,0.]))
			choices.append([j,g,cover])
			lanes_bias.append(bias)
	if choices.is_empty(): return
	if total>0 and passed[s]<3:
		features.append(PackedFloat32Array([1,ready,urgency,minf(1.,reserve/120.),balance,risk,b.heat,b.income/3.,
			0,0,0,0,0,0,0,float(contact)/total,float(stock)/total,0,ready,minf(1.,reserve/120.)]))
		lanes_bias.append(0.)
	var selected:=dispatch.choose(b.tactics,b.time,s,-1,features,lanes_bias)
	if selected==choices.size():
		passed[s]+=1
		waited[s]+=1
		return
	passed[s]=0
	if (ai or b.pilot[s]) and not dispatch.training:
		selected=b.field_policy.gate(b,s,empty,selected,choices,lanes,terrain,features,dispatch.last_scores)
	var gate:int=choices[selected][0]
	var group=choices[selected][1]
	var rough:float=choices[selected][2]
	var ids:=[]
	var picks:=[]
	var title:=""
	if modern:
		var choice:=formation.select(b,s,budget,roles,foe_roles,contact,rough,gate)
		if choice<0: return
		ids=formation.base[choice].duplicate()
		title=b.data.formations[choice/2].name
		picks=[choice/2,choice%2]
	else:
		var strength:=maxi(1,total)
		for phase in 2:
			var pool:Array=CORE if phase==0 else SUPPORT
			var legal:=[]
			features=[]
			var cap:int=budget-b.cost(ids)-(support_floor if phase==0 else 0)
			for i in pool.size():
				var kit:Array=pool[i]
				var price:int=b.cost(b.economy.cheapest(kit) if learned else kit)
				if price>cap: continue
				var shape:=[0.,0.,0.,0.,0.,0.]
				var at:=0.
				var repeat:=0.
				var share:=1./kit.size()
				for id in kit:
					var model:Dictionary=b.data.units[id]
					shape[model.k]+=share
					if model.at_capacity: at+=share
					if ids.has(b.Eras.sku(id,b.Eras.EARLY) if learned else id): repeat+=share
				var armor:float=(foe_roles[1]+foe_roles[2]) / float(maxi(1,seen))
				var foot:float=foe_roles[0]/float(maxi(1,seen))
				var mobility:float=shape[1]+shape[3]
				var overlap:=0.
				for k in 6: overlap+=shape[k]*roles[k]/strength
				var heavy:float=shape[2]+at
				features.append(PackedFloat32Array(shape+[at,price/400.,minf(1.,cap/550.),float(phase),
					overlap,repeat,armor*heavy,foot*(shape[4]+shape[2]),rough*shape[0],(1.-rough)*mobility,
					(1.-minf(1.,roles[4]*10./strength))*shape[4],risk*mobility,shape[3]*(1.-minf(1.,roles[3]*7./strength)),balance*mobility]))
				legal.append(i)
			var pick:int=legal[mix.choose(b.tactics,b.time,s,phase,features)]
			picks.append(pick)
			ids.append_array(b.economy.cheapest(pool[pick]) if learned else pool[pick])
		title=NAMES[picks[0]]+"·"+WINGS[picks[1]]
	if b.air.auto_enabled: b.air.director.augment(b,s,ids,budget,modern,ai)
	if learned: b.economy.equip(b,s,ids,budget,purchases[s])
	elif modern: formation.equip(b,s,ids,budget,purchases[s])
	else: b.Eras.fit(b,s,ids,budget,purchases[s])
	if not ai and not b.loadouts[s].is_empty():
		ids=b.Loadout.fit(b.data.units,b.loadouts[s],ids,budget)
		if ids.is_empty():return
	var adding:bool=group!=null
	if not adding:
		group=empty if empty!=null else b.create(s,"",gate,ai)
		group.entry=lanes[gate]
		group.center=group.entry
		group.label=title
	if b.buy(group,ids):
		gates[s][gate]+=1
		purchases[s]+=1
		spend[s]+=b.cost(ids)
		if adding: expanded[s]+=1
		if log_actions: events.append([b.time,s,gate,int(adding),picks[0],picks[1],b.cost(ids),reserve,group.id])
