extends RefCounted
## All distances in 2 m world units. Only area orders and flag control
## expand with the theatre. Do not rescale weapon reach, speed or shell damage.
const Pace=preload("res://sim/pace.gd")
const POINT:=57.
const LARGE_POINT:=100.
const ARTILLERY:=160.
const CORE:=60.
const EDGE:=110.
const SNOW:=140.
const LIMIT:=275.
var point:float
var artillery:float
var core:float
var edge:float
var snow:float
var limit:float

func _init(extent:float):
	var t:=clampf(inverse_lerp(4.,10.,extent/Pace.WORLD_PER_KM),0.,1.)
	point=roundf(lerpf(POINT,LARGE_POINT,t))
	artillery=roundf(lerpf(ARTILLERY,260.,t))
	core=roundf(lerpf(CORE,110.,t))
	edge=roundf(lerpf(EDGE,200.,t))
	snow=roundf(lerpf(SNOW,230.,t))
	limit=roundf(lerpf(LIMIT,450.,t))

func snapshot() -> Dictionary:
	return {"point":point,"artillery":artillery,"core":core,"edge":edge,"snow":snow,"limit":limit}
