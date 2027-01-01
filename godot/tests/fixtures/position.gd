extends RefCounted
# The two initial lines are authored. Sight, squad tactics, movement and fire
# run from tick one, with no preset target or forced firing position.
const Place=preload("res://tests/fixtures/approach.gd")
const CASES:=[
	{"label":"坦克短停","origin":Vector2(1250,1542),"start":53,"unit":5,"slot":0,"zoom":12.},
	{"label":"反坦克手","origin":Vector2(1255,516),"start":65,"unit":6,"slot":0,"zoom":16.},
	{"label":"行进换位","origin":Vector2(1578,1266),"start":44,"unit":7,"slot":0,"zoom":11.},
]
const CENTER:=Vector2(1250,1542)
const START:=53
# Real decisions in the current plains encounter. Retain CASES for the
# original training replays and use the same openings for both UI checks.
const VIEW_CASES:=[
	{"origin":Vector2(1366,770),"start":18,"unit":5,"zoom":12.},
	{"origin":Vector2(832,792),"start":2,"unit":6,"zoom":16.},
	{"origin":Vector2(388,604),"start":2,"unit":0,"zoom":11.},
]

static func actor(b,id:int):
	# Destroyed squads can disappear from the roster during warm-up.
	for u in b.groups[0].units:
		if u.id==id: return u
	return null

# Use the same warm-up and camera anchor for both versions. Toggling
# happens just before the first decision that is visible in the recording.
static func stage(b,index:int,compare:bool) -> Vector2:
	return stage_case(b,CASES[index],compare)

static func stage_case(b,preset:Dictionary,compare:bool) -> Vector2:
	setup(b,preset.start-1,preset.origin)
	var anchor:Vector2=b.groups[0].center
	var u=actor(b,preset.unit)
	if u: anchor=u.people.pos[0] if u.people.foot else u.pos
	if compare and b.tactics: b.tactics.positions.enabled[0]=false
	b.step()
	return anchor

static func setup(b,warmup:=START,origin:=CENTER):
	b.pilot=[false,false]
	b.air.auto_enabled=false
	var left=b.groups[0]
	left.label="先遣群"
	var right=b.groups[1]
	right.label="警戒群"
	var px:=origin.x
	var py:=origin.y
	Place.place(b,left,[[2,1,px-99,py-37],[7,1,px-79,py-28],[1,1,px-107,py-12],[0,1,px-81,py],
		[6,1,px-75,py+14],[10,0,px-93,py+24],[7,2,px-80,py+37],[11,2,px-105,py+50]])
	Place.place(b,right,[[8,1,px+80,py-40],[9,1,px+95,py-25],[0,1,px+52,py-11],
		[1,1,px+86,py+3],[6,1,px+70,py+20],[10,1,px+119,py+39],[8,1,px+85,py+58]])
	b.issue(left,b.ADVANCE,PackedVector2Array([origin+Vector2(91,-58),origin+Vector2(91,67)]))
	b.issue(right,b.ADVANCE,PackedVector2Array([origin+Vector2(-47,64),origin+Vector2(-47,-51)]))
	for i in warmup: b.step()
