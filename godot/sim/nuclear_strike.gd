extends RefCounted
## One player authorization per match. A scheduled strike owns its target
## and resolves exactly once, before normal casualty processing.
const WARNING:=40
const CORE:=60.
const EDGE:=110.
const BLAST:={"kind":"nuclear","indirect":true,"damage":1.0,"vs":[1.,1.,1.,1.,1.,1.,1.]}
var due:=-1
var impact:=-1
var target:=Vector2.ZERO
var disabled:=""

func ready(b) -> bool:
	return b.escalation.level==1 and due<0 and b.winner<0

func request(b,p:Vector2) -> bool:
	if not ready(b) or not b.environment.inside(p): return false
	target=p
	due=b.time+WARNING
	return true

func step(b):
	if due>=0 and impact<0 and b.time>=due:
		impact=b.time
		resolve(b)

static func strength(distance:float) -> float:
	return 1.-smoothstep(CORE,EDGE,distance)

func resolve(b):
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
			if d>=EDGE: continue
			var health:float=u.people.max_hp if foot else u.model.hp
			var amount:=health*(12. if d<=CORE else 1.25*strength(d))
			b.weapons.damage(b,u,BLAST,null,target,amount,j if foot else -1,Vector2.INF,0)
	var env=b.environment
	# One global event per match. Check footprints, including bridges crossing
	# the target, even if the impact point lies over water.
	for i in env.props.hp.size():
		if env.props.hp[i]<=0: continue
		var d:float=env.props.distance(target,i)
		if d<EDGE: env.damage(i,env.props.full[i]*1.4*strength(d))
	b.quarters.flush(b,null,0)
	for i in b.points.size():
		if b.point_masks[i] and target.distance_to(b.points[i])<=CORE:
			disabled+=b.point_ids[i]
			b.disable_point(i)

func snapshot(b) -> Dictionary:
	return {"ready":ready(b),"due":due,"target":target,"impact":impact,"disabled":disabled}
