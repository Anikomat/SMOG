extends RefCounted
## No spotter and no homing. Choose the entire pattern at authorization,
## independently of contacts, movement, hits, and the simulation RNG stream.
const RADIUS:=preload("res://sim/support_ranges.gd").ARTILLERY
const INITIAL:=90*5
const WARNING:=15
const DURATION:=125
const COOLDOWN:=750
const FLIGHT:=14
const ROUNDS:=38
const FIRST_RADIUS:=8.
const HE:={"kind":"shell","support":"artillery","indirect":true,"blast":24.,"damage":66.,
	"vs":[1.35,.83,.36,1.06,1.23,1.48,.92],"pen":12.,"chemical":false,"era":1}
var allied_ai:=false
var team:int
var target:=Vector2.ZERO
var origin:=Vector2.ZERO
var due:=-1
var impact:=-1
var end:=-1
var available:=INITIAL
var launched:=0
var landed:=0
var ticks:=PackedInt32Array()
var locations:=PackedVector2Array()

func _init(side:int=0):
	team=side

func ready(b) -> bool:
	return b.winner<0 and b.readiness(team,allied_ai).permits("artillery") and b.time>=available

func request(b,p:Vector2) -> bool:
	if not ready(b) or not b.environment.inside(p): return false
	target=p
	due=b.time+WARNING
	end=due+DURATION
	impact=-1
	available=b.time+COOLDOWN
	launched=0
	landed=0
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash([b.rng.seed,team,b.time,roundi(p.x*4.),roundi(p.y*4.)])
	# Extend the centre of the friendly reinforcement edge past the map.
	var gate:Array=b.data.entries[team][1]
	var half:float=b.map.extent*.5
	var direction:=Vector2(gate[0],gate[1])-Vector2.ONE*half
	if direction.is_zero_approx(): direction=Vector2.LEFT if team==0 else Vector2.RIGHT
	origin=Vector2.ONE*half+direction*((half+240.)/maxf(absf(direction.x),absf(direction.y)))
	ticks.resize(ROUNDS)
	locations.resize(ROUNDS)
	for i in ROUNDS:
		# Jitter within time strata, keeping the first and final hits fixed.
		var offset:=i*(DURATION-1.)/(ROUNDS-1)
		if i>0 and i<ROUNDS-1: offset+=rng.randf_range(-1.25,1.25)
		ticks[i]=due+roundi(offset)
		# Reject points over the edge instead of piling rounds on the boundary.
		var radius:float=FIRST_RADIUS if i==0 else b.ranges.artillery-HE.blast
		locations[i]=p
		for attempt in 24:
			var at:=p+Vector2.from_angle(rng.randf()*TAU)*sqrt(rng.randf())*radius
			if b.environment.inside(at):
				locations[i]=at
				break
	return true

func step(b):
	if due<0 or landed==ROUNDS or b.winner>=0: return
	while launched<ROUNDS and ticks[launched]-FLIGHT<=b.time:
		var flight:int=ticks[launched]-b.time
		if flight>0:
			# Public shell effects have no actual shooter, hit, or unit ID.
			b.weapons.shots.append([origin,locations[launched],"shell",team,true,
				[1,0,flight*b.DT],0,false,HE.blast])
		launched+=1
	while landed<ROUNDS and ticks[landed]<=b.time:
		if impact<0: impact=b.time
		# impact expects the opposing team. Its normal gunner-less path
		# attributes friendly fire, collapses and crew losses to 1-opponent.
		b.weapons.impact(b,locations[landed],1-team,HE)
		landed+=1

func snapshot(b) -> Dictionary:
	# Expose only shells already in flight, never candidates or hit results.
	var incoming:=PackedVector3Array()
	for i in range(landed,launched):
		incoming.append(Vector3(locations[i].x,locations[i].y,ticks[i]))
	return {"team":team,"ready":ready(b),"target":target,"due":due,"impact":impact,
		"end":end,"available":available,"origin":origin,"incoming":incoming}
