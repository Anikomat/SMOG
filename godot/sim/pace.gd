extends RefCounted
# Game seconds per wall second at 1x. Battle still advances in fixed 200 ms
# simulation steps. Offline training runs those same steps without sleeping.
const CLOCK := 0.85
const MARCH := 0.88
# Keep rifle, machine-gun and launcher teams in their original load order.
# A soldier closing a gap has a small reserve over the marching squad.
const ON_FOOT := 0.45
const REGROUP := 1.30
const RELOAD := 1.20

# One tactical travel clock for tracked units, rotorcraft and fixed wings.
# The original BMP-2 road pace (9 x MARCH x 1.5) represents 65 km/h.
# This is solely a distance conversion. Income, service and reloads use DT.
const METRES:=10.
const TRAVEL_SECONDS:=9.*MARCH*1.5*METRES*3.6/65.
const MAP_PER_MPS:=TRAVEL_SECONDS/METRES

static func kmh(map_speed:float) -> float:
	return map_speed*3.6/MAP_PER_MPS

static func from_kmh(kph:float) -> float:
	return kph*MAP_PER_MPS/3.6

static func elapsed(real_seconds:float, speed:int) -> float:
	return real_seconds * speed * CLOCK

# Called once on fresh, era-expanded models. Keep nominal speed and cycle
# common to simulation, UI, ammunition, anti-air fire, and individual weapons.
static func configure(models:Array):
	for m in models:
		if m.has("cruise_kmh"):
			m.speed=from_kmh(m.cruise_kmh[m.era])
		else:
			m.speed *= MARCH * (ON_FOOT if m.k==0 else 1.)
		for w in m.weapons:
			w.cycle *= RELOAD
		if m.has("aa"):
			m.aa.cycle = m.weapons[0].cycle

# One simulation tick at the soldier's own location, including ground,
# weather and debris. Used by both movement and firing-position estimates.
static func foot_step(b,u,p:Vector2) -> float:
	var cell:int=b.map.index(p)
	return u.model.step_speed*REGROUP*u.speed[b.map.tiles[cell]]*b.environment.mobility(cell,true,false)
