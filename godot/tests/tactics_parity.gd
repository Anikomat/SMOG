extends SceneTree
## Exercise only the tactical switches. The rest of the simulation uses
## identical kernels in both runs, including the map and weapon checks.
const Profile=preload("res://tests/sim_profile.gd")
const Session=Profile.Session
const Relay=preload("res://sim/relay.gd")

func _init():
	if not preload("res://sim/compute.gd").enabled:
		print("SKIP tactical kernels unavailable")
		quit()
		return
	for method:StringName in [&"tactical_policy",&"relay_watch",&"lane_choice",&"cover_choice"]:
		if not ClassDB.class_has_method(&"SmogKernel",method):
			printerr("Missing tactical kernel ",method)
			quit(1)
			return
	for key in ["freight","moscow"]:
		var sims:Array[Session]=[]
		for i in 2:
			var s:=Session.new(Profile.Maps.load_map(Profile.Maps.folder(key),true,false))
			var b:=s._battle
			b.parallel=false
			b.tactics.packed_policy=bool(i)
			b.tactics.doctrine.packed_lane=bool(i)
			b.defilade.packed_cover=bool(i)
			Profile.deploy(b,160,key=="moscow")
			sims.append(s)
		var times:=[0,0]
		for t in 50:
			var state:=[null,null]
			for j in 2:
				var i:=(j+t)%2
				Relay.packed_watch=bool(i)
				var s:=sims[i]
				var b:=s._battle
				var start:=Time.get_ticks_usec()
				b.step()
				times[i]+=Time.get_ticks_usec()-start
				state[i]=[s._snapshot(true),Profile.digest(b),b.defilade.kinds,b.tactics.doctrine.lanes,b.tactics.calls]
				for u in b.living:
					state[i].append([u.id,u.covered_from,u.avoid,u.route,u.posture,u.pace,u.shape,u.aim,u.hold_fire,
						u.intent_pace,u.intent_shape,u.intent_lead,u.people.watch,u.people.guard,u.people.handoff])
			if state[0]!=state[1]:
				printerr("Tactical mismatch ",key," step ",t)
				quit(1)
				return
		print("TACTICAL PARITY ",key," 50 steps, script and native usec ",times)
	quit()
