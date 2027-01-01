extends SceneTree
## Verify independent launch records, hit ownership, team damage and
## overlapping countdowns. No time advances through a live AI turn here.
const Session=preload("res://sim/session.gd")
const Arena=preload("res://tests/arenas.gd")
var failures:=0
var checks:=0

func check(ok:bool,reason:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",reason)

func _init():
	var data:=Arena.arena(777,0)
	data.grid.fill(0)
	data.points=[[310,186,-1],[75,186,0],[182,360,1]]
	var sim:=Session.new(data)
	var b:=sim._battle
	b.pilot=[false,false]
	var support=b.support
	var targets:=[Vector2(310,186),Vector2(75,186)]
	var victims:=[]
	for team in 2:
		var site:Array=[]
		for side in 2:
			var g=b.groups[side]
			g.size+=1
			g.roster.append(2)
			site.append(b.spawn(g,2,targets[team]+Vector2(0,12*side)))
		victims.append(site)
		b.escalation.level=2
		check(not support.request(b,team,"nuclear",targets[team]),"requires D1")
		b.escalation.level=1
		b.time=5*team
		check(not support.request(b,team,"nuclear",Vector2.INF),"invalid point preserves authorization")
		check(support.request(b,team,"nuclear",targets[team]),"per-team launch")
		check(not support.request(b,team,"nuclear",targets[1-team]),"no retarget")
	var prior:Dictionary=support.snapshot(b)
	for team in 2:
		var state:Dictionary=prior.nukes[team]
		check(state.team==team and state.target==targets[team] and state.impact<0,"assigned target")
		check(state.start==5*team and state.due-state.start==40,"warning interval")
		check(state.source.x<0. if team==0 else state.source.x>b.map.extent,"source outside firing edge")
		b.time=state.due-1
		support.step(b)
		check(victims[team][0].hp>0. and victims[team][1].hp>0.,"warning does no damage")
		b.time+=1
		support.step(b)
		support.step(b)
		b.environment.flush(b)
		check(state.impact<0 and support.nukes[team].impact==b.time,"detached launch snapshot")
		for unit in victims[team]:
			check(unit.hp<=0. and unit.last_hit_team==team,"hit owned by firing team")
		check(b.discipline.destroyed[team]==1,"one friendly kill charged to its own side")
		check(support.nukes[team].impact_losses==[1,1],"per-impact losses exclude earlier deaths")
		check(not support.nukes[team].snapshot(b).has("impact_losses"),"no hidden losses in player snapshots")
		check(b.map.craters.size()==team+1,"one terrain impact per shot")
		check(not support.request(b,team,"nuclear",targets[team]),"no immediate repeat")
	print("NUCLEAR SIDES checks ",checks," failures ",failures)
	quit(1 if failures else 0)
