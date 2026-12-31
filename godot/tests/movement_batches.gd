extends SceneTree
## Compare the command-local rank cache with the single-unit query, then
## exercise the smaller movement batches against the serial script path.
const Profile=preload("res://tests/sim_profile.gd")
const Battle=Profile.Battle
const Compute=Battle.Compute
var errors:=0
var checks:=0

func check(ok:bool,detail:String):
	checks+=1
	if ok: return
	if errors<5: printerr("FAIL ",detail)
	errors+=1

func ranks():
	var models:=[{"k":0,"id":0},{"k":4,"id":4},{"k":1,"id":Battle.Catalog.GUN},{"k":2,"id":2}]
	var g:=Battle.Group.new()
	for i in 160:
		g.roster.append((i*7+i/3)%models.size())
		if i%7==0: continue # Paid slot without a current unit.
		var u:=Battle.Squad.new()
		u.model=models[g.roster[i]]
		u.slot=i if i%5 else -1
		g.units.push_front(u)
	for order in 3:
		if order==1: g.roster.resize(75)
		if order==2: g.roster.clear()
		var batch:=Battle.Motion.Parking.new()
		for i in g.units.size():
			var u:=g.units[i]
			check(g.position_in_rank(models,u,i)==batch.position_in_rank(models,g,u,i),
				"rank order %d unit %d"%[order,i])

func game(native:bool,workers:bool) -> Profile.Session:
	var previous:=Compute.enabled
	var parallel:=Compute.parallel
	Compute.enabled=native
	Compute.parallel=workers
	var s:=Profile.Session.new(Profile.Maps.load_map(Profile.Maps.folder("freight"),true,false))
	Profile.deploy(s._battle,86)
	Compute.enabled=previous
	Compute.parallel=parallel
	return s

func _init():
	ranks()
	var reference:=game(false,false)
	var candidate:=game(Compute.enabled,true)
	for tick in 24:
		reference._battle.step()
		candidate._battle.step()
		check(reference._snapshot(true)==candidate._snapshot(true),"frame %d"%tick)
		check(Profile.digest(reference._battle)==Profile.digest(candidate._battle),"state %d"%tick)
		if tick==0 and Compute.enabled: check(candidate._battle.traffic._packed,"native traffic")
	print("MOVEMENT BATCHES native ",Compute.enabled," checks ",checks," failures ",errors)
	quit(int(errors>0))
