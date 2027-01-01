extends RefCounted
const Squad=preload("res://sim/squad.gd")
const Terrain=preload("res://sim/terrain.gd")

# Terminal concealment is separate from the ray through intervening trees.
const WOOD_SIGHT_SQ:=.68*.68

# Ground identification is separate from the area a sensor surveys. An
# occupied car is a vehicle. A gun flash only restores normal detectability,
# never an observation through a wall, smoke or the back of a hill.
const SIGNATURES:=4
const DETECTION:=[
	[1.,.55,.38,.22], # ordinary vehicle
	[1.,.72,.56,.36], # dismounted observer
	[1.,.68,.46,.30], # reconnaissance
	[1.,.42,.27,.15]] # aerial survey of a dismounted squad

static func sensor(u:Squad) -> int:
	if not u or u.aerial: return 3
	if u.role==3: return 2
	return int(u.people.foot and not u.riding_car())

static func signature(map:Terrain,u:Squad,now:int) -> int:
	var cell:=map.index(u.pos)
	var woods:=SIGNATURES if u.altitude<=3. and wooded_cell(map,cell) else 0
	if not u.people.foot or u.riding_car() or now-u.last_shot<=15: return woods
	var cover:=map.cover_at(cell)>=.34 or u.garrison>=0
	if u.prone or (u.engagement and u.engagement.low) or (cover and not u.moving): return woods+3
	return woods+(2 if cover or not u.moving else 1)

static func detection_sq(kind:int,profile:int) -> float:
	var scale:float=DETECTION[kind][profile%SIGNATURES]
	return scale*scale*(WOOD_SIGHT_SQ if profile>=SIGNATURES else 1.)

# A shared contact can guide movement and supporting fire, but a crew
# still needs to resolve an individual for direct fire. An occupied
# vehicle, a marked firing window or a recent muzzle flash gives a larger
# aiming reference. These are game distances, not weapon range changes.
const RESOLUTION:=[INF,285.,216.,145.]

static func identifies(b,u:Squad,v:Squad) -> bool:
	if not v.people.foot or u.people.foot or v.garrison>=0: return true
	var profile:=signature(b.map,v,b.time)
	var kind:=sensor(u)
	var d2:=u.pos.distance_squared_to(v.pos)
	var optics:float=u.model.sight*b.map.visibility
	if d2>optics*optics*detection_sq(kind,profile): return false
	var limit:float=RESOLUTION[profile%SIGNATURES]
	if kind==2: limit*=1.28
	return d2<=limit*limit

static func in_woods(map:Terrain,point:Vector2,altitude:float) -> bool:
	return altitude<=3. and wooded_cell(map,map.index(point))

static func wooded_cell(map:Terrain,cell:int) -> bool:
	return map.tiles[cell]==2 and map.obscurity[cell]<3
const Pace=preload("res://sim/pace.gd")
const SAFETY_FAN:=2.35
const INFANTRY_HEIGHT:=1.48

# Heights in metres above the terrain. Positions in the horizontal plane
# use the simulation's horizontal scale.
static func height(u:Squad) -> float:
	return eye_height(u.people.foot,u.role==2,u.garrison,u.altitude if u.aerial else 0.)

static func eye_height(foot:bool,tank:bool,room:int,altitude:float) -> float:
	if altitude>3.: return altitude
	if room>=0: return 3.25
	return INFANTRY_HEIGHT if foot else (2.38 if tank else 2.15)

static func air_capable(w:Dictionary) -> bool:
	return w.kind in ["auto","rifle","mg","hmg"] or w.get("air_only",false)

const AIR_ARC:=[-1.32,.75]
const AT_ARC:=[-.48,.61]
const RIFLE_ARC:=[-1.45,1.45]
const OPEN_ARC:=[-INF,INF]
const ARCS:={"cannon":[-.115,.29],"light":[-.115,.29],"missile":[-.18,.42],"rocket":[-.18,.42],
	"auto":[-.20,2.75],"hmg":[-.27,1.73],"mg":[-.17,.38]}
const HEAVY:=["missile","rocket","auto","cannon","light"]

static func arc_limits(u,w:Dictionary) -> Array:
	if u.aerial: return AIR_ARC
	if u.people.foot: return AT_ARC if w.anti_tank else RIFLE_ARC
	return ARCS.get(w.kind,OPEN_ARC)

static func within_arc(u,w:Dictionary,horizontal:float,rise:float) -> bool:
	if absf(rise)<.01: return true
	var slope:=rise/maxf(.5,horizontal*Pace.METRES)
	var limits:=arc_limits(u,w)
	return slope>=limits[0] and slope<=limits[1]

static func visible(b,a:Vector2,u:Squad,v:Squad) -> bool:
	var ha:=height(u)
	var hb:=height(v)
	if ha>4. or hb>4.:
		return b.map.air_clear(a,ha,v.pos,hb,u.garrison,v.garrison)
	return b.map.clear(a,v.pos,true,u.garrison,v.garrison,ha,hb)

static func safety_fan(w:Dictionary,d:float,moving:bool) -> float:
	var heavy:bool=w.kind in HEAVY
	var factor:float=clampf(d/maxf(w.range,.1),0.,1.)
	return minf(SAFETY_FAN,(.35+1.75*factor*factor+(.32 if moving else 0.))*(1. if heavy else .47))

static func can_reach(b,u:Squad,v:Squad,w:Dictionary,a:Vector2,p:Vector2,seat:=-1,safety:=true) -> bool:
	if u.embarked() or v.embarked() or v.hp<=0. or u.hp<=0. or v.team==u.team: return false
	var airborne:bool=v.altitude>3.
	if airborne and not air_capable(w): return false
	var ha:=height(u)
	var hb:=height(v)
	var start:float=b.map.altitude(a)+ha
	var end:float=b.map.altitude(p)+hb
	var d:=a.distance_to(p)
	if d<w.min or d>w.range or not within_arc(u,w,d,end-start): return false
	if (airborne or u.aerial) and d*d+(end-start)*(end-start)/(Pace.METRES*Pace.METRES)>w.range*w.range: return false
	if ha>4. or hb>4.:
		if not b.map.air_clear(a,ha,p,hb,u.garrison,v.garrison): return false
		if b.map.obstruction(a,p,start,end,u.garrison,v.garrison)<1.: return false
	elif b.map.native:
		if not b.map.ground_sight(a,p,start,end,u.garrison,v.garrison,true): return false
	elif not b.map.foliage(a,p) or b.map.obstruction(a,p,start,end,u.garrison,v.garrison)<1.: return false
	if safety:
		# Risk is estimated before drawing the actual round. A long shot with a
		# high-damage weapon requires more clearance near the intended target.
		var fan:=safety_fan(w,d,u.moving)
		if b.traffic.risky(b,u,v,seat,a,p,start,end,fan):
			b.discipline.blocked(u,b.time)
			return false
	return true

static func arc_rise(distance:float) -> float:
	return clampf(Pace.metres(distance)*.71,26.,540.)

static func arc_clear(b,u,dest:Vector2,target:=-1) -> bool:
	var start:float=b.map.altitude(u.pos)+2.
	var end:float=b.map.altitude(dest)+1.
	var rise:=arc_rise(u.pos.distance_to(dest))
	return b.map.obstruction(u.pos,dest,start,end,-1,target,rise)>=1.
