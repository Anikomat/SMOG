extends RefCounted
## One local storm per side. Only authorization and timing cross the
## presentation boundary. Exposure uses actual soldier positions.
const Front=preload("res://sim/snow_front.gd")
const RADIUS:=Front.START
const LIMIT:=Front.LIMIT
var flow:=PackedByteArray()
var wind:=Vector2.ZERO
const WARNING:=15
const DURATION:=375
const COOLDOWN:=1050
const PERIOD:=5
const COLD:={"kind":"blizzard","indirect":true,"damage":1.,"vs":[1.,1.,1.,1.,1.,1.,1.]}
var allied_ai:=false
var team:int
var target:=Vector2.ZERO
var due:=-1
var impact:=-1
var end:=-1
var available:=-1
var last_pulse:=-1

func _init(side:=0):
	team=side

func ready(b) -> bool:
	return team in [0,1] and b.winner<0 and b.readiness(team,allied_ai).permits("blizzard") and b.time>=available

func request(b,p:Vector2) -> bool:
	if not ready(b) or not b.environment.inside(p): return false
	target=p
	due=b.time+WARNING
	impact=-1
	end=due+DURATION
	available=b.time+COOLDOWN
	last_pulse=-1
	flow=PackedByteArray()
	return true

func step(b):
	if due<0 or b.time<due or b.time>=end or b.winner>=0: return
	if impact<0:
		impact=b.time
		wind=b.environment.climate.wind
		flow=Front.flood(b.map,target,wind,b.ranges.limit)
	if b.time==last_pulse or (b.time-impact)%PERIOD!=0: return
	last_pulse=b.time
	var extent:=Front.reach(float(b.time-impact)/DURATION,b.ranges.snow,b.ranges.limit)
	for u in b.living:
		# The carrier absorbs exposure until dismount. The usual damage
		# path applies terrain cover and the building's current condition.
		if u.hp<=0. or u.aerial or u.staging or u.embarked(): continue
		var foot:bool=u.people.foot
		var hp:float=u.people.max_hp if foot else u.model.hp
		var fraction:=.78 if foot else (.23 if u.protection==2 else .38)
		var pulse:=hp*fraction*PERIOD/DURATION
		for seat in (u.people.health.size() if foot else 1):
			if foot and u.people.health[seat]<=0.: continue
			var p:Vector2=u.people.pos[seat] if foot and u.garrison<0 else u.pos
			var cost:=Front.path(flow,p-target,b.ranges.limit)
			if cost>=extent: continue
			var amount:=pulse*(1.-smoothstep(.5*extent,extent,cost))
			b.weapons.damage(b,u,COLD,null,p,amount,seat if foot else -1,Vector2.INF,team)

func snapshot(b) -> Dictionary:
	return {"team":team,"ready":ready(b),"target":target,"due":due,
		"impact":impact,"end":end,"available":available,"flow":flow,"wind":wind}
