extends "res://tests/field_arena.gd"
var survey:=preload("res://tests/site_measure.gd").new()
var sides:=[{"distance":0.,"holding":0,"running":0},{"distance":0.,"holding":0,"running":0}]

func before_deploy(b,job):
	if not survey.configure(b,job): push_error("Cannot install positions")

func after_step(b):
	for u in b.living:
		if u.hp<=0. or u.state!=0 or u.role>3 or u.aerial or u.defence: continue
		var a:Dictionary=sides[u.team]
		a.distance+=u.pos.distance_to(u.prev)
		if u.fire_site:
			if u.fire_site.arrived>=0: a.holding+=1
			else: a.running+=1

func report(b) -> Dictionary:
	var output:=survey.result()
	for t in 2:
		var lost:=0.
		var live:=0
		for g in b.groups:
			if g.team!=t: continue
			lost+=g.lost_value
			for u in g.units: live+=int(u.hp>0)
		sides[t].merge({"vp":b.scores[t],"loss":lost,"live":live})
	output["stats"]=sides
	return output
