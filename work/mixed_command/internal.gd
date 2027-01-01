extends RefCounted
## A one-badge, one-order alternative. Call only inside the study fixture.
## Do not add extra capture positions, alter the order ID or grant vision.
const B=preload("res://sim/battle.gd")
const Parking=B.Motion.Parking
const Squad=B.Squad
const Group=B.Group

# Study a real information constraint. Wait through one normal spotting
# cycle before choosing the frontage. Use only reports that remain current,
# and public building geometry along the destination. No scenario ID here.
static func choose(b,g) -> int:
	if g.size!=12 or g.units.is_empty() or g.retreat or g.mode!=b.ADVANCE: return 0
	var at:Vector2=g.line[0].lerp(g.line[-1],.5)
	var tanks:=0
	for other in b.living:
		if other.team==g.team or other.seen<b.time or other.embarked() or other.hp<=0.: continue
		if other.role==2 and other.pos.distance_to(g.center)<=other.model.directRange:
			tanks+=1
	# Interrupting a boarding pair on the second line would cause a
	# dismount. Let the original move stand in this case.
	if tanks>=2:
		if not g.units.any(func(u):return u.slot<6 and u.role<4): return 0
		if not g.units.any(func(u):return u.slot>=6 and u.role<4): return 0
		for u in g.units:
			if u.slot>=6 and (u.rider or u.ride): return 0
		return 7
	var houses:=0
	for id in b.map.structures.nearby(at,100.):
		if b.environment.props.kind[id]==b.environment.props.HOUSE and b.environment.props.pos[id].distance_squared_to(at)<=10000.:
			houses+=1
	if houses>=3: return 6
	return 0

# Preserve the normal frontage/parking algorithm; supply independent rank
# indices within one order. Guns and trucks keep their normal rear offsets.
class Ranks extends Parking:
	var waves:=false
	func position_in_rank(models:Array,g:Group,u:Squad,index:int) -> Vector2i:
		var front:=Vector2i.ZERO
		var support:=Group.echelon(u.model)
		for v in g.units:
			if Group.echelon(v.model)!=support: continue
			if waves:
				if (u.slot<6)!=(v.slot<6): continue
			elif u.people.foot!=v.people.foot: continue
			if v.slot<u.slot: front.x+=1
			front.y+=1
		return front

# For the isolation test only, remove access to IFV taxis, as in the two
# pure groups. Organic squad cars and the underlying passenger logic remain.
class OwnCars extends "res://sim/transport.gd":
	var side:int
	func plan(b,g:Group):
		if g.team!=side: super.plan(b,g)

# Defer only the route. The second element remains fully on the field with
# sensors, local cover, targeting and fire, as with an ordinary stop order.
# New commands always win, including a player's release.
class Delay extends "res://sim/reinforcements.gd":
	var group_id:int
	var order_id:int
	var release_at:int
	var routes:={}
	func assemble(b,g):
		super.assemble(b,g)
		if g.id!=group_id or routes.is_empty(): return
		if g.order_id!=order_id or g.retreat:
			routes.clear()
			return
		if b.time<=release_at and g.release_until<b.time: return
		for u in g.units:
			if not routes.has(u.id) or u.hp<=0. or u.state: continue
			u.goals=routes[u.id]
			u.route.clear()
			u.leg=0
			u.waypoint=0
			u.retry=0
			u.march_since=-1
			u.next_plan=b.time
		routes.clear()

static func install(b,g,plan:int):
	var marker:int=g.order_id
	if plan in [6,7,9]:
		var ranks=Ranks.new()
		ranks.waves=plan==7
		for i in g.units.size():
			var u=g.units[i]
			B.Motion.assign(b,g,u,i,ranks)
			ranks.reserve(u,true)
	if plan in [7,8]:
		var pause=Delay.new()
		pause.group_id=g.id
		pause.order_id=g.order_id
		pause.release_at=b.time+60
		b.reinforcements=pause
		for u in g.units:
			if u.slot>=6:
				pause.routes[u.id]=u.goals.duplicate()
				u.goals.clear()
		assert(pause.routes.size()<=6)
	if plan==9:
		var transport=OwnCars.new()
		transport.side=g.team
		b.transport=transport
	assert(g.order_id==marker and g.size==12 and g.units.size()<=12 and b.groups.size()==2)
