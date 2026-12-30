extends RefCounted
const Pace=preload("res://sim/pace.gd")
const SAFETY_FAN:=2.35

# Heights in metres above the terrain. Positions in the horizontal plane
# use the simulation's horizontal scale.
static func height(u) -> float:
	if u.aerial and u.altitude>3.: return u.altitude
	if u.garrison>=0: return 3.25
	return 1.48 if u.people.foot else (2.38 if u.role==2 else 2.15)

static func air_capable(w:Dictionary) -> bool:
	return w.kind in ["auto","rifle","mg","hmg"] or w.get("air_only",false)

static func within_arc(u,w:Dictionary,horizontal:float,rise:float) -> bool:
	if absf(rise)<.01: return true
	var slope:=rise/maxf(.5,horizontal*Pace.METRES)
	if u.aerial: return slope>=-1.32 and slope<=.75
	if u.people.foot:
		if w.anti_tank: return slope>=-.48 and slope<=.61
		return absf(slope)<=1.45
	match w.kind:
		"cannon","light": return slope>=-.115 and slope<=.29
		"missile","rocket": return slope>=-.18 and slope<=.42
		"auto": return slope>=-.20 and slope<=2.75
		"hmg": return slope>=-.27 and slope<=1.73
		"mg": return slope>=-.17 and slope<=.38
	return true

static func visible(b,a:Vector2,u,v) -> bool:
	var ha:=height(u)
	var hb:=height(v)
	if ha>4. or hb>4.:
		return b.map.air_clear(a,ha,v.pos,hb,u.garrison,v.garrison)
	return b.map.clear(a,v.pos,true,u.garrison,v.garrison,ha,hb)

static func safety_fan(w:Dictionary,d:float,moving:bool) -> float:
	var heavy:bool=w.kind in ["missile","rocket","auto","cannon","light"]
	var factor:float=clampf(d/maxf(w.range,.1),0.,1.)
	return minf(SAFETY_FAN,(.35+1.75*factor*factor+(.32 if moving else 0.))*(1. if heavy else .47))

static func can_reach(b,u,v,w:Dictionary,a:Vector2,p:Vector2,seat:=-1,safety:=true) -> bool:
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
	elif not b.map.foliage(a,p): return false
	if b.map.obstruction(a,p,start,end,u.garrison,v.garrison)<1.: return false
	if safety:
		# Risk is estimated before drawing the actual round. A long shot with a
		# high-damage weapon requires more clearance near the intended target.
		var fan:=safety_fan(w,d,u.moving)
		if b.traffic.intercept(b,u,v,seat,a,p,start,end,true,fan).y>=0.:
			b.discipline.blocked(u,b.time)
			return false
	return true

static func arc_clear(b,u,dest:Vector2,target:=-1) -> bool:
	var start:float=b.map.altitude(u.pos)+2.
	var end:float=b.map.altitude(dest)+1.
	var rise:float=clampf(u.pos.distance_to(dest)*1.42,26.,540.)
	return b.map.obstruction(u.pos,dest,start,end,-1,target,rise)>=1.
