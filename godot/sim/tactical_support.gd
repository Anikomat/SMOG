extends RefCounted
## All four skills use the battle clock. The simulation owns cooldowns,
## targets and effects even when authority changes hands mid-mission.
const Nuclear=preload("res://sim/nuclear_strike.gd")
const Artillery=preload("res://sim/offmap_artillery.gd")
const Blizzard=preload("res://sim/blizzard.gd")
const Picture=preload("res://sim/support_target.gd")
const STAND_TIME:=300
const STAND_COOLDOWN:=900
const REVIEW:=25
# With no more reinforcements, a SAM or a damaged survivor may have no
# way to kill its opponent. Keep the normal threshold in the opening rush.
const DUEL_DELAY:=300
var nukes:Array[Nuclear]=[Nuclear.new(0),Nuclear.new(1)]
var batteries:Array[Artillery]=[Artillery.new(0),Artillery.new(1)]
var blizzards:Array[Blizzard]=[Blizzard.new(0),Blizzard.new(1)]
var stand_until:=[-1,-1]
var available:=[-1,-1]
var next_review:=[7,19]

var allied_ai:=false

func _init(ai:=false):
	allied_ai=ai
	for ability in nukes+batteries+blizzards:
		ability.allied_ai=ai

func holding(team:int,tick:int) -> bool:
	return tick<stand_until[team]

func can_stand(b,team:int) -> bool:
	return not b.deathmatch and b.winner<0 and b.readiness(team,allied_ai).permits("stand") and b.time>=available[team]

func request(b,team:int,action:String,p:=Vector2.INF) -> bool:
	if team not in [0,1] or b.winner>=0: return false
	match action:
		"nuclear": return nukes[team].request(b,p)
		"artillery": return batteries[team].request(b,p)
		"blizzard": return blizzards[team].request(b,p)
		"stand":
			if not can_stand(b,team): return false
			stand_until[team]=b.time+STAND_TIME
			available[team]=b.time+STAND_COOLDOWN
			for g in b.groups:
				if not g.alive or g.team!=team or g.allied_ai!=allied_ai: continue
				b.Reinforcements.release(b,g)
			return true
	return false

func decide(b,team:int) -> bool:
	var n:=nukes[team]
	var a:=batteries[team]
	var w:=blizzards[team]
	if not (n.ready(b) or w.ready(b) or a.ready(b) or can_stand(b,team)): return false
	var picture:=Picture.new(b,team)
	var duel:bool=b.deathmatch and b.time-b.deathmatch_at>=DUEL_DELAY
	if picture.contacts.size()<(1 if duel else 5): return false
	picture.avoid(n,b.ranges.edge,b.time)
	picture.avoid(a,b.ranges.artillery,b.time)
	picture.avoid(w,b.ranges.limit,b.time)
	if n.ready(b):
		var p:=picture.choose(b.ranges.edge,9,b.ranges.core)
		if p.is_finite(): return request(b,team,"nuclear",p)
	if can_stand(b,team) and picture.threatened(b,team,allied_ai): return request(b,team,"stand")
	if w.ready(b):
		var p:=picture.choose(b.ranges.snow,1 if duel else 7)
		if p.is_finite(): return request(b,team,"blizzard",p)
	if a.ready(b):
		var p:=picture.choose(b.ranges.artillery,1 if duel else 5)
		if p.is_finite(): return request(b,team,"artillery",p)
	return false

func step(b):
	for team in 2:
		if (allied_ai or b.pilot[team]) and b.time>=next_review[team] and b.winner<0:
			next_review[team]=b.time+(2*REVIEW if decide(b,team) else REVIEW)
	for team in 2:
		batteries[team].step(b)
		blizzards[team].step(b)
		nukes[team].step(b)

func snapshot(b,viewer:=0) -> Dictionary:
	var out:={"nukes":[],"batteries":[],"blizzards":[],"stands":[]}
	for team in 2:
		out.nukes.append(nukes[team].snapshot(b))
		out.batteries.append(batteries[team].snapshot(b))
		out.blizzards.append(blizzards[team].snapshot(b))
		out.stands.append({"team":team,"ready":can_stand(b,team),"end":stand_until[team],"available":available[team]})
	if viewer:
		for rows in out.values():
			rows.reverse()
			for item in rows: item.team^=1
	# Preserve the old player-only strike projection for recorded exercises.
	out.merge(out.nukes[0])
	return out
