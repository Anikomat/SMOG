extends RefCounted
# Game seconds per wall second at 1x. Battle still advances in fixed 200 ms
# simulation steps. Offline training runs those same steps without sleeping.
const CLOCK := 1.
const REGROUP := 1.30
const RELOAD := 1.20
# Applied after era rounding, once per model. Buildings keep their own scale.
const UNIT_HP := 2.
# Relative to the authored hull/section, after era rounding.
const GROUND_HP:=[.55,.42,.39,.38,.40,.46]

# Horizontal world space is shared by the renderer, mobility and every weapon.
# An authored map coordinate expands to 1.25 world units (2.5 metres).
const METRES := 2.
const TRAVEL_SECONDS := 1.
const MAP_PER_MPS := TRAVEL_SECONDS / METRES
const WORLD_PER_KM := 1000. / METRES
# Mid-era design speeds in km/h. Foot and rotorcraft use open terrain.
# Vehicles use a road reference so the terrain bonus is not counted twice.
const SPEED_KMH := [5.2,65.,60.,90.,60.,80.,4.8,4.2,80.,70.,50.,70.,65.,44.,60.,50.,60.,80.,270.,50.,80.]

static func units(metres:float) -> float:
	return metres / METRES

static func metres(distance:float) -> float:
	return distance * METRES

static func map_km(extent:float) -> int:
	return roundi(extent / WORLD_PER_KM)

static func kmh(map_speed:float) -> float:
	return map_speed*3.6/MAP_PER_MPS

static func from_kmh(kph:float) -> float:
	return kph*MAP_PER_MPS/3.6

static func elapsed(real_seconds:float, speed:int) -> float:
	return real_seconds * speed * CLOCK

# Called once on fresh, era-expanded models. Keep nominal speed and cycle
# common to simulation, UI, ammunition, anti-air fire, and individual weapons.
static func configure(models:Array,mobility:Array):
	for m in models:
		if m.has("cruise_kmh"):
			m.speed=from_kmh(m.cruise_kmh[m.era])
		else:
			var reference:float=SPEED_KMH[m.id]
			if m.k!=0: reference*= [.92,1.,1.07][m.era]/mobility[m.k][1]
			m.speed=from_kmh(reference)
		for w in m.weapons:
			w.cycle *= RELOAD
		if m.has("aa"):
			m.aa.cycle = m.weapons[0].cycle

# One simulation tick at the soldier's own location, including ground,
# weather and debris. Used by both movement and firing-position estimates.
static func foot_step(b,u,p:Vector2) -> float:
	var cell:int=b.map.index(p)
	return u.model.step_speed*REGROUP*u.speed[b.map.tiles[cell]]*b.environment.mobility(cell,true,false)
