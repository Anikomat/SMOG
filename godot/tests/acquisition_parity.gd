extends SceneTree
## Run the combined and split native fire paths in lockstep. Compare each
## ordered volley and individual reload, including deaths during the tick.
const Profile=preload("res://tests/sim_profile.gd")
const Battle=Profile.Battle
var errors:=0
var checks:=0

func check(ok:bool,context:String):
	checks+=1
	if ok: return
	if errors<8: printerr("FAIL ",context)
	errors+=1

func scenario(key:String,count:int,ticks:int,mixed:bool):
	var ref:=Profile.Session.new(Profile.Maps.load_map(Profile.Maps.folder(key),true,false))._battle
	var sim:=Profile.Session.new(Profile.Maps.load_map(Profile.Maps.folder(key),true,false))._battle
	Profile.deploy(ref,count,mixed)
	Profile.deploy(sim,count,mixed)
	ref.weapons.table.combined=false
	var split_us:=0
	var combined_us:=0
	var candidates:=0
	for i in ticks:
		if i%2:
			sim.step()
			ref.step()
		else:
			ref.step()
			sim.step()
		split_us+=ref.timings[2]
		combined_us+=sim.timings[2]
		candidates+=sim.weapons.tested
		var where:="%s tick %d"%[key,i+1]
		check(ref.weapons.tested==sim.weapons.tested,where+" candidate count")
		check(ref.weapons.shots==sim.weapons.shots,where+" ordered shots")
		check(ref.discipline.withheld==sim.discipline.withheld,where+" safety vetoes")
		check(ref.weapons.selection.pending==sim.weapons.selection.pending,where+" reservations")
		check(Profile.digest(ref)==Profile.digest(sim),where+" combat state")
		if errors: return
		for j in sim.living.size():
			var a:Battle.Squad=ref.living[j]
			var b:Battle.Squad=sim.living[j]
			check(a.cooldown==b.cooldown and a.blocked_tick==b.blocked_tick and a.panels==b.panels
				and a.people.health==b.people.health and a.people.reload_at==b.people.reload_at
				and a.people.selected_ids==b.people.selected_ids and a.people.selected_ticks==b.people.selected_ticks,
				where+" unit "+str(a.id))
	check(sim.weapons.table.loadouts.size()>=4 and ref.weapons.table.loadouts.is_empty(),"exercised both paths")
	check(sim.living.size()<count and sim.weapons.fired>0 and candidates>0,"casualties and acquisition")
	print("ACQUISITION ",key," units ",count," steps ",ticks," candidates ",candidates,
		" shots ",sim.weapons.fired," combat mean ms split/combined %.3f/%.3f"%[split_us*.001/ticks,combined_us*.001/ticks])

func _init():
	if not Battle.Weapons.Compute.enabled or not ClassDB.class_has_method(&"SmogKernel",&"acquire"):
		print("Acquisition test requires the combined native kernel")
		quit(int("--require-native" in OS.get_cmdline_user_args()))
		return
	scenario("freight",240,70,false)
	scenario("plains",200,42,true)
	print("ACQUISITION PARITY checks ",checks," failures ",errors)
	quit(int(errors>0))
