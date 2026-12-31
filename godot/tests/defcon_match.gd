extends SceneTree
## Real two-sided autopilot. No accelerated escalation, scripted orders,
## fabricated contacts or forced targets. Timings are in simulation seconds.
const Session=preload("res://sim/session.gd")
const Maps=Session.Battle.Maps
func _init():
	var name:="moscow" if "--moscow" in OS.get_cmdline_user_args() else "freight"
	var s:=Session.new(Maps.load_map(Maps.folder(name),true,false))
	if s.data.get("map_id","")!=name:
		printerr("FAIL absent map ",name)
		quit(1)
		return
	var b=s._battle
	b.pilot=[true,true]
	var last:=5
	var uses:=[PackedInt32Array([0,0,0,0]),PackedInt32Array([0,0,0,0])]
	var hits:=[0,0]
	var e=b.escalation
	var ok:=true
	for tick in Maps.TIME_LIMIT+12000:
		b.step()
		if b.time%1500==0:
			print("SAMPLE ",name," ",b.time," alive ",b.living.size()," points ",b.scores," flags ",b.points.size()-b.point_masks.count(0)," visibility ",b.map.atomic_visibility)
		if b.time==e.first_contact: print("CONTACT ",b.time*.2)
		if last!=e.level:
			print("DEFCON ",e.level," at ",b.time*.2," scores ",b.scores," heat ",b.heat)
			ok=ok and last==e.level+1
			last=e.level
		for side in 2:
			var a=b.support.batteries[side]
			var w=b.support.blizzards[side]
			var n=b.support.nukes[side]
			var launches:=[a.due-a.WARNING,b.support.stand_until[side]-b.support.STAND_TIME,w.due-w.WARNING,n.due-n.WARNING]
			for i in 4:
				if b.time!=launches[i]: continue
				uses[side][i]+=1
				if i==0: ok=ok and b.time>=a.INITIAL
				if i==3: ok=ok and n.objective(b.points,b.point_masks,n.target,b.ranges.point)>=0
				ok=ok and e.level<=[5,3,2,1][i]
				print("CALL t=",b.time*.2," side=",side," D",[5,3,2,1][i]," active ",b.living.size())
			if n.impact==b.time:
				hits[side]+=1
				ok=ok and n.impact==n.due and hits[side]<=uses[side][3]
				print("IMPACT ",b.time*.2," side=",side," point ",n.disabled," alive ",b.living.size())
		if b.winner>=0: break
	# A skill may legitimately remain unused when no cluster is observed.
	ok=ok and b.winner>=0 and last==1 and b.map.craters.size()==hits[0]+hits[1]
	for side in 2: ok=ok and uses[side][0]>0 and hits[side]<=uses[side][3]
	print("MATCH ",name," steps ",b.time," duel ",b.deathmatch_at," dust ",1.-b.map.atomic_visibility," winner ",b.winner," scores ",b.scores," uses ",uses," impacts ",hits," OK ",ok)
	quit(int(not ok))
