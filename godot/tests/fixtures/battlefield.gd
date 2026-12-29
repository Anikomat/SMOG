extends RefCounted
# Controlled events for tests of destruction and bridge repairs.
# The formations use the normal chain of command and contact rules.
const Era=preload("res://sim/eras.gd")
const FOCUS:=Vector2(491.,499.)
const ZOOM:=6.45
static func folder() -> String:
	return ProjectSettings.globalize_path("res://assets/crossing")

const EVENTS := [
	{"after":2.2,"action":"impact","at":[444,513],"radius":11,"energy":74},
	{"after":4.6,"action":"impact","at":[452,487],"radius":10,"energy":86},
	{"after":7.8,"action":"damage","target":"crossing","amount":90},
	{"after":8.6,"action":"impact","at":[436,487],"radius":13,"energy":79},
	{"after":10.4,"action":"wreck","at":[472,500],"model":10,"team":1,"heading":0.17,"turret":2.7},
	{"after":11.4,"action":"damage","target":"crossing","amount":115},
	{"after":12.3,"action":"impact","at":[556,483],"radius":12,"energy":97},
	{"after":15.6,"action":"destroy","target":"crossing"},
	{"after":18.4,"action":"front","mode":"squall","seconds":9.5},
	{"after":40,"action":"front","mode":"overcast","seconds":12}
]

static func setup(b):
	for event in EVENTS: b.environment.schedule(event,0)
	b.pilot=[false,false]
	for side in 2:
		var g=b.groups[side]
		g.label="西岸混成群" if side==0 else "东岸机动群"
		g.replenish=false
		g.feed=true
		var sign_x:=1. if side==0 else -1.
		var rows:=[[3,52,8],[0,59,21],[6,62,-24],[1,76,1],[0,74,17],[2,95,0],[12,96,-21],[0,112,6],[8,124,14],[5,182,24]]
		g.size=rows.size()
		for r in rows:
			var sku:=Era.sku(r[0],1)
			g.roster.append(sku)
			b.spawn(g,sku,Vector2(504.-sign_x*r[1],499.+r[2]))
		b.issue(g,b.ADVANCE,PackedVector2Array([Vector2(504.+sign_x*27,482),Vector2(504.+sign_x*27,516)]))
