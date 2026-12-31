extends SceneTree
## Compare release, armour and blast resolution with the same targeting
## kernels. Check individual injuries and the HUD fields omitted by digest.
const Profile=preload("res://tests/sim_profile.gd")
const Battle=Profile.Battle
const Weapons=Battle.Weapons

func state(b:Battle) -> Array:
	var rows:=[Profile.digest(b),b.rng.state,b.weapons.shots.duplicate(),b.weapons.tested]
	for u in b.living:
		rows.append([u.id,u.hp,u.people.health.duplicate(),u.panels,u.last_face,u.last_pen,u.last_plate,u.last_hit])
	return rows

func scenario(use_native:bool) -> Array:
	Weapons.settlement=use_native
	var b:=Profile.Session.new(Profile.Maps.load_map(Profile.Maps.folder("freight"),true,false))._battle
	Profile.deploy(b,96,true)
	b.traffic.rebuild(b)
	var target:=b.living[0].pos
	var shell:Dictionary=b.data.units[4].weapons[0]
	# The second burst reuses the same body list after casualties.
	for i in 2: b.weapons.impact(b,target,1,shell)
	var rows:=[state(b)]
	for tick in 32:
		b.step()
		rows.append(state(b))
	return rows

func _init():
	if not Weapons.settlement or not Weapons.Compute.enabled:
		printerr("Settlement parity requires the current native extension")
		quit(1)
		return
	var baseline:=scenario(false)
	var actual:=scenario(true)
	for i in baseline.size():
		if baseline[i]!=actual[i]:
			printerr("Settlement diverged at step ",i)
			quit(1)
			return
	print("Settlement parity passed, repeated blast and 32 mixed-era ticks")
	quit()
