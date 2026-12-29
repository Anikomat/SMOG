extends "res://tests/field_arena.gd"
# These labels are collected after the simulation. Nothing in the game
# sees the opponent's knowledge of a squad or its uninterrupted exposure.
var motion:=0
var moving_seen:=0
var moving_bare:=0
var open_crossing:=0
var halted:=0
var stop_bare:=0
var in_fight:=0
var in_motion:=0
var split:=0
var covered_by_fire:=0
var rest_shots:=0
var soldier_shots:=0
var foot_cover:=0
var feet:=0
var combat_moves:=0
var streaks:={}
var longest:={}
var advanced:=0.
var moved:=0.
var first_cap:=-1
var support_ticks:=0
var support_fire:=0
var policy

func before_deploy(b,job):
	if job.has("variant"):
		policy=b.tactics.approach
		if job.variant=="active":
			if not (policy.enabled==[true,true] and policy.relay==[true,true] and policy.escort==[true,true] and policy.secure==[true,true] and policy.layers.size()==6):
				push_error("Default movement policy is incomplete")
		else:
			policy.configure(job.variant,job.get("model_path",""))

func after_step(b):
	var now:int=b.time
	for member in b.living:
		if member.covering_ally<0: continue
		support_ticks+=1
		for q in b.weapons.shots:
			if q.size()>10 and q[10]==8*member.id: support_fire+=1
	if first_cap<0 and now%5==0:
		for i in mini(5,b.points.size()):
			if b.owner[i]!=-1:
				first_cap=now
				break
	if now<50: return
	for u in b.living:
		var g=b.groups[u.group]
		if u.role>=4 or u.aerial or u.defence or u.hp<=0 or u.state!=0 or g.retreat:
			streaks.erase(u.id)
			continue
		var moving:bool=u.pos.distance_squared_to(u.prev)>.01
		var cover:bool=b.map.tiles[b.map.index(u.pos)] in [2,3]
		var unguarded:bool=not cover and u.seen>=now and u.engaged_until<now
		if moving:
			motion+=1
			moving_bare+=int(unguarded)
			moving_seen+=int(u.seen>=now)
			open_crossing+=int(u.seen>=now and not cover)
			moved+=u.pos.distance_to(u.prev)
			if u.leg<u.goals.size():
				var dst:Vector2=u.goals[u.leg]
				advanced+=u.prev.distance_to(dst)-u.pos.distance_to(dst)
		else:
			halted+=1
			stop_bare+=int(unguarded)
		if unguarded:
			var run:int=streaks.get(u.id,0)+1
			streaks[u.id]=run
			longest[u.id]=maxi(run,longest.get(u.id,0))
		elif streaks.has(u.id): streaks.erase(u.id)
		var m=u.people
		if not m.foot or g.mode!=b.ADVANCE or u.leg>=u.goals.size(): continue
		var fight:bool=maxi(u.engaged_until,u.contact_until)>=now
		if not fight: continue
		in_fight+=1
		var walking:=0
		var holding:=0
		var covering:=0
		for j in m.health.size():
			if m.health[j]<=0: continue
			feet+=1
			foot_cover+=int(b.map.tiles[b.map.index(m.pos[j])] in [2,3])
			var step:bool=m.pos[j].distance_squared_to(m.prev[j])>.01
			var fired:bool=m.last_shot[j]==now
			soldier_shots+=int(fired)
			rest_shots+=int(fired and not step)
			walking+=int(step)
			holding+=int(not step)
			covering+=int(fired and not step)
		if walking:
			in_motion+=1
			if holding: split+=1
			if covering: covered_by_fire+=1
		combat_moves+=int(moving)

func report(b) -> Dictionary:
	var bouts:=longest.values()
	bouts.sort()
	var result:={"support_ticks":support_ticks,"support_fire":support_fire,"moving_bare":100.*moving_bare/maxi(1,motion),
		"moving_seen":100.*moving_seen/maxi(1,motion),"uncovered":100.*open_crossing/maxi(1,motion),
		"stationary_bare":100.*stop_bare/maxi(1,halted),
		"advance_ratio":100.*advanced/maxf(1.,moved),"travel":moved,"motion":motion,
		"p90_streak":bouts[floori(.90*bouts.size())]*b.DT if bouts.size() else 0.,
		"first_cap":first_cap*b.DT if first_cap>=0 else -1.,
		"stationary_fire_pct":100.*rest_shots/maxi(1,soldier_shots),
		"moving_with_fire_pct":100.*covered_by_fire/maxi(1,in_motion),
		"mixed_pct":100.*split/maxi(1,in_motion),"member_cover_pct":100.*foot_cover/maxi(1,feet),
		"combat_moves":combat_moves,"combat_ticks":in_fight,"fire_ticks":covered_by_fire,
		"shots_on_foot":soldier_shots,"still_shots":rest_shots,"foot_moves":in_motion,
		"vp":b.scores[0]+b.scores[1],"captures":5-b.owner.slice(0,5).count(-1)}
	if policy:
		result.merge(policy.audit())
	return result
