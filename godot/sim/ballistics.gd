extends RefCounted
const Pace=preload("res://sim/pace.gd")
# Per-model gameplay ranges in metres, indexed by the original weapon slots.
# The infantry catalogue subsequently copies the RPK and AKS slots.
const METRES:=[
	[400,350],[2000,4000,1000],[2500,1000,1800],[2000,1000],
	[17300,1000],[],[500,400],[2000,400],[2000,1000],[2000,2000,1000],
	[2000,1000],[3000,1000,1800],[800,1000],[1500,1000],[15200],[37500],[],[]]
# Maximum fractional damage loss, accuracy loss, and angular spread multiplier.
const PROFILE:={
	"rifle":[.45,.58,1.15],"mg":[.4,.56,1.2],"hmg":[.34,.5,1.05],
	"auto":[.28,.48,1.],"light":[.23,.48,1.1],"cannon":[.18,.42,.9],
	"rocket":[.04,.58,1.3],"missile":[0.,.2,.6],"shell":[0.,0.,1.]}

# Infantry, IFV/APC, heavy armour, scout, gun, soft truck, tracked carrier.
# The same coefficients govern shot selection and final damage.
const MATCHUPS:={
	"rifle":  [1.,.018,0.,.14,.055,1.18,.035],
	"mg":     [1.22,.035,0.,.21,.075,1.34,.07],
	"hmg":    [1.34,.36,0.,.95,.55,1.55,.49],
	"auto":   [1.4,1.18,.075,1.55,1.35,1.52,1.25],
	"light":  [1.15,1.25,.36,1.32,1.21,1.16,1.18],
	"cannon": [1.42,1.43,1.12,1.23,1.24,1.12,1.31],
	"rocket": [0.,1.65,1.85,1.11,1.18,.42,1.36],
	"missile":[0.,1.52,1.96,1.06,1.18,.3,1.32],
	"shell":  [1.35,.83,.29,1.06,1.23,1.48,.92]}
# Gameplay arming distances in metres. Keep close support launchers usable
# in towns while denying artillery fire inside the battery safety radius.
const MIN_METRES:={1:65.,7:50.,4:600.,14:600.,15:600.}
# Gameplay radii, not diameters. A tank round splashes nearby infantry
# only when it strikes an infantry target. Artillery also affects hulls.
const BLAST_METRES:={14:42.,4:52.,15:66.}
const CANNON_RADIUS:=20./Pace.METRES
const AT_LOAD:={0:3,7:5,1:4}
const AT_SUPPLY:=6.
const COST:={"rifle":1.1,"mg":1.6,"hmg":1.8,"auto":3.,"light":3.,"cannon":4.,
	"rocket":AT_SUPPLY,"missile":AT_SUPPLY,"shell":8.}

static func scatter(distance:float,reach:float,spread:float,moving:bool) -> float:
	return Pace.units(spread*(62.+16.*sqrt(Pace.metres(distance)/400.)+76.*distance/reach)*(1.5 if moving else 1.))

static func splash(distance:float,radius:float) -> float:
	var t:=clampf(1.-distance/radius,0.,1.)
	return t*t*(2.-t)

static func configure(data:Dictionary):
	for m in data.units:
		var slots:Array=METRES[int(m.id)]
		m.protection=6 if m.id==16 else m.k
		m.at_capacity=AT_LOAD.get(m.id,0)
		m.min_cost=INF
		m.range=0.
		m.directRange=0.
		for i in slots.size():
			var w:Dictionary=m.weapons[i]
			w.vs=MATCHUPS[w.kind]
			w.anti_tank=w.kind in ["rocket","missile"]
			w.cost=COST[w.kind]
			if w.kind=="shell":
				w.blast=Pace.units(BLAST_METRES[m.id])
				w.cost=6.25 if m.id==14 else (10. if m.id==15 else 8.)
			if not w.anti_tank: m.min_cost=minf(m.min_cost,w.cost)
			w.range=Pace.units(slots[i])
			w.min=Pace.units(MIN_METRES.get(int(m.id),0.)) if w.min>0 else 0.
			m.range=maxf(m.range,w.range)
			if not w.indirect: m.directRange=maxf(m.directRange,w.range)

static func falloff(w:Dictionary,d:float) -> float:
	var t:=clampf((d/w.range-.25)/.75,0.,1.)
	return t*t

static func power(w:Dictionary,d:float) -> float:
	return 1.-PROFILE[w.kind][0]*falloff(w,d)

static func accuracy(w:Dictionary,d:float) -> float:
	return minf(.97,w.accuracy+.08)*(1.-PROFILE[w.kind][1]*falloff(w,d))

# Outer semi-minor radius in world units. Direct shots draw in the hit
# ellipse or in the surrounding miss annulus, once per burst.
static func deviation_limit(w:Dictionary,d:float,retained:float,moving:=false,spread:=-1.) -> float:
	if spread<0.:
		var q:=clampf(d/w.range,0.,1.)
		var multiplier:=.7+.94*(1.-retained) if retained>=0. else (1. if moving else .7)
		spread=PROFILE[w.kind][2]*(.4+q*q*1.4)*multiplier
	return 1.+spread*(1.+minf(10.,Pace.metres(d)*.017))

static func deviation(rng:RandomNumberGenerator,w:Dictionary,d:float,chance:float,moving:bool,retained:=-1.,spread:=-1.) -> Vector2:
	var r:=rng.randf()
	var angle:=rng.randf()*TAU
	var distance:=sqrt(r/chance) if r<chance else 1.+(deviation_limit(w,d,retained,moving,spread)-1.)*sqrt((r-chance)/(1.-chance))
	return Vector2(cos(angle)*1.35,sin(angle))*distance

static func inside(delta:Vector2) -> bool:
	return (delta.x/1.35)**2+delta.y*delta.y<=1.
