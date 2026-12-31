extends SceneTree
# Fixed opening clash. Measure withdrawals independently from service trips
# and local damage reactions. No orders or purchases after the initial push.
const Battle=preload("res://sim/battle.gd")
const KITS:=[[0,6,7,0,0,6,7,0,0,6],[2,1,9,11,2,1,9,11,1,2],[0,1,7,2,0,8,6,2,3,0]]
const RUNS:=6
const STEPS:=300

func trial(seed_id:int,kit:Array) -> Array:
	var grid:=PackedByteArray()
	grid.resize(80*80)
	var b:=Battle.new(seed_id,{"extent":640,"grid":grid,"elevation":PackedInt32Array(Array(grid)),
		"points":[[320,320,-1]],"entries":[[[1,80],[1,320],[1,560]],[[639,80],[639,320],[639,560]]]})
	b.pilot=[false,false]
	b.air.auto_enabled=false
	var states:={}
	var pulled:=[false,false]
	var retreats:=0
	var service:=0
	var dodges:=0
	var lost_at_30:=0
	var retreat_ticks:=0
	for team in 2:
		var g:=b.groups[team]
		g.size=kit.size()
		g.roster=kit.duplicate()
		g.replenish=false
		var x:=242 if team==0 else 398
		for i in kit.size():
			var u:=b.spawn(g,kit[i],Vector2(x,248+16*i))
			u.cooldown.fill(0.)
			u.heading=PI*team
			u.face=u.heading
			u.gun_yaw=u.heading
			states[u.id]=Vector2i.ZERO
		var goal:=346 if team==0 else 294
		b.issue(g,b.ADVANCE,PackedVector2Array([Vector2(goal,248),Vector2(goal,392)]))
	for step in STEPS:
		b.step()
		for g in b.groups:
			if g.retreat and not pulled[g.team]: retreats+=1
			pulled[g.team]=g.retreat
			if g.retreat: retreat_ticks+=1
		for u in b.living:
			var prior:Vector2i=states[u.id]
			var dodging:=int(u.avoid_until>b.time and not u.concealment)
			if u.state==Battle.Rotation.OUTBOUND and prior.x==Battle.Rotation.FRONT: service+=1
			if dodging and not prior.y: dodges+=1
			states[u.id]=Vector2i(u.state,dodging)
		if step==149: lost_at_30=states.size()-b.living.size()
	return [lost_at_30,states.size()-b.living.size(),retreats,retreat_ticks,service,dodges]

func _init():
	var total:=[0,0,0,0,0,0]
	print("lost30 / lost60 / group retreats / retreat ticks / service / evasions")
	for i in KITS.size():
		var row:=[0,0,0,0,0,0]
		for k in RUNS:
			var values:=trial(715+17*k,KITS[i])
			for j in values.size():
				row[j]+=values[j]
				total[j]+=values[j]
		print("kit ",i," ",row)
	print("ENDURANCE ",total," starting units ",RUNS*60)
	quit()
