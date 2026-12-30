extends SceneTree
# No accelerated escalation. Autopilot supplies both armies and fires no
# strategic skill. Exercise one manual command when it becomes available.
const Session=preload("res://sim/session.gd")
const Maps=Session.Battle.Maps
func _init():
	var s:=Session.new(Maps.load_map(Maps.folder("freight")))
	var b=s._battle
	b.pilot=[true,true]
	var last:=5
	var id:=0
	var hit:=0
	var friend:=0
	var enemy:=0
	var e=b.escalation
	var manual:="--observe" not in OS.get_cmdline_user_args()
	var ok:=true
	for tick in 7500:
		b.step()
		if last!=e.level:
			print("DEFCON ",e.level," at ",b.time*.2," scores ",b.scores," heat ",b.heat)
			ok=ok and last==e.level+1 and b.strike.due<0
			if e.level==4:
				print("CONTACT ground shots ",b.weapons.shots.size()," air rounds ",b.air.combat.rounds.size()," damage heat ",b.heat)
			last=e.level
			if b.strike.ready(b) and manual:
				s._apply(["nuclear",b.points[id]])
				ok=ok and b.strike.due==b.time+40
		if manual and b.strike.due==b.time+1:
			for u in b.living:
				if u.pos.distance_to(b.strike.target)<56.:
					if u.team==0: friend+=1
					else: enemy+=1
		if b.strike.impact==b.time:
			hit+=1
			print("IMPACT ",b.time*.2," point ",b.strike.disabled," nearby before ",[friend,enemy]," alive ",b.living.size()," friendly cost ",b.discipline.cost[0])
			ok=ok and b.point_masks[id]==0 and b.strike.impact==b.strike.due
		if b.winner>=0: break
	ok=ok and b.winner>=0 and last==1 and hit==int(manual)
	print("MATCH steps ",b.time," winner ",b.winner," scores ",b.scores," impacts ",hit," OK ",ok)
	quit(int(not ok))
