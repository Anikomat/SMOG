extends RefCounted
## Wire format is retained for saved exercises. Decode on the simulation
## thread. Never look up an object or relinquish AI control before validation.
const Battle=preload("res://sim/battle.gd")

static func order(groups:Array,mode:int,route:PackedVector2Array) -> Array:
	return ["order",groups.duplicate(),mode,route.duplicate()]

static func buy(group:int,models:Array,label:String="") -> Array:
	var command:=["buy",group,models.duplicate()]
	if not label.is_empty(): command.append(label)
	return command

static func assignment(flight:int,task:int) -> Array:
	return ["air_assign",flight,task]

static func selection(ids) -> bool:
	if not ids is Array: return false
	for id in ids:
		if not id is int: return false
	return true

static func valid(c) -> bool:
	if not c is Array or c.size()<2 or not c[0] is String: return false
	var n:int=c.size()
	match c[0]:
		"weather": return c[1] is String
		"duration": return c[1] is int and c[1] in Battle.Maps.MINUTES
		"hour","rate","opening": return (c[1] is float or c[1] is int) and is_finite(c[1])
		"pilot": return c[1] is bool
		"stand": return n==2 and c[1] is bool and c[1]
		"nuclear","blizzard","artillery": return n==2 and c[1] is Vector2 and c[1].is_finite()
		"zone": return c[1] is Vector3 and c[1].is_finite()
		"air_auto","air_replace","new","support","budget": return c[1] is int
		"air_buy": return c[1] is int and (n==2 or c[2] is int)
		"gate","air_priority": return n>=3 and c[1] is int and c[2] is int
		"air_bomb": return n==3 and c[1] is int and c[2] is Vector2 and c[2].is_finite()
		# Older exercises include a fourth integer. It no longer limits targeting.
		"air_assign": return (n==3 or (n==4 and c[3] is int)) and c[1] is int and c[2] is int
		"feed","replenish": return c[1] is int and (n==2 or c[2] is bool)
		"release","halt","back","undo": return selection(c[1])
		"priority","tempo","density","columns": return n>=3 and selection(c[1]) and c[2] is int
		"order": return n>=4 and selection(c[1]) and c[2] is int and c[3] is PackedVector2Array
		"fresh": return n>=4 and c[1] is Array and c[2] is int and c[3] is String
		"buy": return n>=3 and c[1] is int and c[2] is Array and (n==3 or c[3] is String)
	return false

static func apply(b:Battle,c,side:=0):
	if not valid(c): return
	if b.deathmatch and c[0] in ["new","fresh","buy","gate","priority","replenish","release",
			"budget","air_buy","air_replace","air_auto","air_priority","nuclear","opening","rate","duration"]: return
	# All group actions are player-side and tolerate stale selections.
	if c[0] in ["feed","support","replenish","gate","buy"] and not b.own_group(c[1],side): return
	match c[0]:
		"weather":
			if b.time==0:
				b.start_weather=str(c[1])
				b.environment.climate.reset(b.start_weather)
				b.map.visibility=b.environment.climate.vision*b.map.atomic_visibility
		"hour":
			if b.time==0:
				b.environment.clock_hour=fposmod(float(c[1]),24.)
				b.environment.start_hour=fposmod(b.environment.clock_hour-b.environment.clock_rate*b.time/18000.,24.)
		"nuclear","blizzard","artillery":
			b.support.request(b,side,c[0],c[1])
		"stand":
			b.support.request(b,side,"stand")
		"air_buy":
			if b.air.buy(b,side,int(c[1]),true,int(c[2]) if c.size()>2 else 1)<0: b.air.event(b,side,"资金不足，未购入机组")
		"air_bomb":
			if b.air.assign(b,side,c[1],Battle.Catalog.CARPET,true,c[2]):
				b.pilot[side]=false
			else: b.air.event(b,side,"轰炸机尚未就绪或目标越界")
		"air_assign":
			if b.air.assign(b,side,c[1],c[2]):
				b.pilot[side]=false
			else: b.air.event(b,side,"无法分派，请检查任务与机组")
		"air_auto","air_priority":
			var flight=b.air.find_flight(side,int(c[1]))
			if flight:
				if c[0]=="air_auto": flight.replenish=not flight.replenish
				else: flight.priority=clampi(int(c[2]),0,2)
		"air_replace":
			if not b.air.replace(b,side,int(c[1])): b.air.event(b,side,"无法补机，请检查余额与空位")
		"feed","replenish":
			var own:=b.own_group(c[1],side)
			var enabled:bool=bool(c[2]) if c.size()>2 else not own.get(c[0])
			own.set(c[0],enabled)
		"priority","tempo","density","release","columns":
			for id in c[1]:
				var g:=b.own_group(id,side)
				if g: configure(b,g,c[0],0 if c[0]=="release" else c[2])
		"budget":
			if side: b.other_budget=c[1]
			else: b.budget=c[1]
		"support": b.groups[c[1]].supporting = not b.groups[c[1]].supporting
		"halt", "back", "undo":
			for id in c[1]:
				var g := b.own_group(id,side)
				if not g: continue
				b.pilot[side]=false
				if c[0] == "halt":
					b.issue(g,Battle.HOLD,PackedVector2Array([g.center]))
				elif c[0] == "back":
					b.issue(g,Battle.MOVE,PackedVector2Array([g.center.move_toward(g.entry,200)]))
				else: b.undo(g)
		"pilot": b.pilot[side] = c[1]
		"rate":
			if b.time==0: b.income=clampf(c[1],0.,5.)
		"duration":
			if b.time==0: b.time_limit=c[1]*300
		"opening": b.set_starting_cash(c[1])
		"zone":
			if side: b.other_zone=c[1]
			else: b.zone=c[1]
		"new":
			if c[1]>=0 and c[1]<b.data.entries[side].size(): b.create(side,"预备群",c[1])
		"gate":
			if c[2]<0 or c[2]>=b.data.entries[side].size(): return
			var p: Array = b.data.entries[side][c[2]]
			var g := b.groups[c[1]]
			g.entry = Vector2(p[0],p[1])
			if g.units.is_empty():
				g.center = g.entry
		"order": issue(b,c[1],c[2],c[3],side)
		"fresh":
			if b.valid_pack(c[1]) and c[2]>=0 and c[2]<b.data.entries[side].size() and b.cost(c[1])<=b.money[side]:
				var fresh := b.create(side,c[3],c[2])
				b.buy(fresh,c[1])
		"buy":
			var g := b.groups[c[1]]
			if b.buy(g, c[2]) and c.size() > 3:
				g.label = c[3]


static func issue(b:Battle,ids:Array,mode:int,route:PackedVector2Array,side:=0):
	if mode<Battle.HOLD or mode>Battle.COLUMN or route.is_empty(): return
	for point in route:
		if not point.is_finite(): return
	for id in ids:
		if b.own_group(id,side):
			b.pilot[side]=false
			b.issue_many(ids,mode,route,side)
			return


static func configure(b:Battle,g:Battle.Group,action:String,value:int):
	match action:
		"priority": g.priority=clampi(value,0,2)
		"tempo":
			if g.tempo!=clampi(value,0,2): Battle.Tactics.Intent.refresh(g,b.time)
			g.tempo=clampi(value,0,2)
			g.release_until=-1
			if g.tempo==Battle.Group.Tempo.PRESSURE: b.Reinforcements.release(b,g)
		"release": b.Reinforcements.release(b,g,true)
		"density":
			var density:=clampi(value,0,2)
			if density==g.density: return
			g.density=density
			Battle.Tactics.Intent.refresh(g,b.time)
			if not g.retreat and g.mode!=b.HOLD and not g.line.is_empty():
				Battle.Motion.reform(b,g)
		"columns":
			g.columns=clampi(value,1,3)
			if g.mode==Battle.COLUMN:
				for i in g.units.size():
					var unit=g.units[i]
					var leg:int=unit.leg
					b.assign(g,unit,i)
					unit.leg=mini(leg,unit.goals.size())

# Only peer orders travel over the LAN. The host assigns ownership and clock.
static func allowed(c,extent:int) -> bool:
	if not valid(c) or c[0] in ["weather","hour","duration","rate","opening","pilot"]: return false
	if c[0]=="budget" and (c[1]<0 or c[1]>100): return false
	if c[0]=="order":
		if c[3].size()>512: return false
		for p:Vector2 in c[3]:
			if not p.is_finite() or p.length()>extent*3.: return false
	if c[0]=="zone" and (c[1].z<0 or c[1].length()>extent*3.): return false
	if c[1] is Vector2 and c[1].length()>extent*3.: return false
	for item in c:
		if item is Array and item.size()>512: return false
		if item is String and item.length()>100: return false
	return true
