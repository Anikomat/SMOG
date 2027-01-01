extends RefCounted
## Each side reloads independently. A scheduled strike owns its target
## and resolves exactly once, before normal casualty processing.
const WARNING:=40
const COOLDOWN:=450
const Ranges=preload("res://sim/support_ranges.gd")
const CORE:=Ranges.CORE
const EDGE:=Ranges.EDGE
const BLAST:={"kind":"nuclear","indirect":true,"damage":1.0,"vs":[1.,1.,1.,1.,1.,1.,1.]}
var due:=-1
var impact:=-1
var available:=-1
var launches:=0
## Simulation diagnostics only. Never expose either team's losses in fog.
var impact_losses:=[0,0]
var target:=Vector2.ZERO
var source:=Vector2.ZERO
var allied_ai:=false
var team:int
var disabled:=""

func _init(side:=0):
	team=side

func ready(b) -> bool:
	return team in [0,1] and b.winner<0 and not b.deathmatch and b.readiness(team,allied_ai).permits("nuclear") \
		and b.time>=available and (due<0 or impact>=0) and b.point_masks.count(0)<b.point_masks.size()

func request(b,p:Vector2) -> bool:
	if not ready(b) or not b.environment.inside(p) or b.sectors.objective(b.points,b.point_masks,p)<0: return false
	target=p
	disabled=""
	impact=-1
	launches+=1
	available=b.time+COOLDOWN
	# Outside opposite edges of the isometric battlefield. Use the same
	# launch position in all snapshots and at every camera zoom.
	source=(Vector2(-.12,.96) if team==0 else Vector2(1.12,.04))*b.map.extent
	due=b.time+WARNING
	return true

func step(b):
	if due>=0 and impact<0 and b.time>=due:
		impact=b.time
		resolve(b)

static func strength(distance:float,core:float,edge:float) -> float:
	return 1.-smoothstep(core,edge,distance)

func resolve(b):
	var core:float=b.ranges.core
	var edge:float=b.ranges.edge
	# Count only health transitions inside this event, including collapsing
	# buildings. Arrivals, retirements and other shots on this tick are not
	# blast casualties. This list lives for just the duration of one impact.
	var alive:=[]
	impact_losses.fill(0)
	for u in b.living:
		if u.hp>0.: alive.append(u)
	# Resolve people before collapsing the building or releasing passengers.
	# Use the same loss, TK, service, casualty and replacement paths as combat.
	for u in b.living:
		if u.hp<=0.: continue
		var foot:bool=u.people.foot
		var enclosed:bool=u.garrison>=0 or u.embarked()
		for j in (u.people.health.size() if foot else 1):
			if foot and u.people.health[j]<=0.: continue
			var pos:Vector2=u.pos if not foot or enclosed else u.people.pos[j]
			var d:=pos.distance_to(target)
			if d>=edge: continue
			var health:float=u.people.max_hp if foot else u.model.hp
			var amount:=health*(12. if d<=core else 1.25*strength(d,core,edge))
			b.weapons.damage(b,u,BLAST,null,target,amount,j if foot else -1,Vector2.INF,team)
	var env=b.environment
	# Check footprints, including bridges crossing
	# the target, even if the impact point lies over water.
	# The largest prop has two 128-unit sides. Include its full half-diagonal.
	for i in env.props.nearby(target,edge+91.):
		if env.props.hp[i]<=0: continue
		var d:float=env.props.distance(target,i)
		if d<edge: env.damage(i,env.props.full[i]*1.4*strength(d,core,edge))
	b.quarters.flush(b,null,team)
	for i in b.points.size():
		if b.point_masks[i] and b.sectors.contains(i,target-b.points[i]):
			disabled+=b.point_ids[i]
			b.disable_point(i)
	b.environment.nuclear_crater(b,target,core,edge,team)
	for u in alive:
		if u.hp<=0.: impact_losses[u.team]+=1

func snapshot(b) -> Dictionary:
	return {"ready":ready(b),"due":due,"target":target,"impact":impact,"disabled":disabled,
		"team":team,"source":source,"available":available,"launches":launches,"start":due-WARNING if due>=0 else -1}
