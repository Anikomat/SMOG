extends SceneTree
const Mix=preload("res://view/combat_audio.gd")
const Fx=preload("res://view/effects.gd")
var scale_factor:=16.
var frame:={"tick":0,"air":{"effects":[],"flak":[],"rounds":[]}}
var fx:=Fx.new()
var mix:=Mix.new()
var center:=Vector2.ZERO

func screen(p:Vector2)->Vector2:
	return Vector2(650,395)+(p-center)*scale_factor

func _init():
	call_deferred("run")

func shoot(kind:String,x:float):
	fx.add([Vector2(x,0),Vector2(-x,0),kind,0,true,[1,.1,.76],0,false])

func tick(dt:float):
	fx.advance(dt)
	frame.tick+=1
	mix.update(self,false,fx.events,frame)

func run():
	var buses:=AudioServer.bus_count
	root.add_child(mix)
	var capture:="--capture" in OS.get_cmdline_user_args()
	var rec:=AudioEffectRecord.new()
	if capture:
		AudioServer.add_bus_effect(0,rec)
		rec.set_recording_active(true)
		await create_timer(.15).timeout
	shoot("rifle",-24)
	tick(0.)
	assert(mix.played==1)
	tick(.01)
	assert(mix.played==1)
	for i in 160:
		match i:
			13: shoot("mg",21)
			29: shoot("auto",-19)
			50: shoot("cannon",16)
			78: shoot("rocket",-28)
			101:
				scale_factor=.15
				shoot("cannon",30)
			123:
				scale_factor=3.
				for n in 500: shoot(Mix.WEAPONS.keys()[n%9],n%120-60)
			131: shoot("shell",75)
		tick(.05)
		if i==2: assert(mix.played==2)
		if capture: await create_timer(.05).timeout
	assert(mix.voices.size()==Mix.LIMIT)
	assert(mix.played<=40 and mix.played>=9)
	if capture:
		await create_timer(1.5).timeout
		scale_factor=15.
		for kind in ["hmg","missile","light"]:
			shoot(kind,-16.)
			for i in 26:
				tick(.05)
				await create_timer(.05).timeout
		frame.air.flak=[{"tick":frame.tick+1,"origin":Vector2(-15,0)}]
		frame.air.rounds=[[Mix.Air.SAM,0,[],null,null,null,0.,Vector3(18,0,0),-1,false]]
		tick(0.)
		frame.air.rounds.clear()
		await create_timer(1.5).timeout
		frame.air.rounds=[[Mix.Air.ROCKET,0,[],null,null,null,0.,Vector3(-12,0,0),-1,true]]
		tick(0.)
		await create_timer(1.2).timeout
		frame.air.rounds.clear()
		frame.air.effects=[[Vector3(14,0,0),3.6,frame.tick+1,true]]
		tick(0.)
		await create_timer(2.3).timeout
		rec.set_recording_active(false)
		var recording:=rec.get_recording()
		assert(recording and recording.data.size()>100000)
		assert(recording.save_to_wav(ProjectSettings.globalize_path("res://../work/audio/mix.wav"))==OK)
		AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
	var before:=mix.played
	mix.toggle()
	shoot("cannon",0.)
	tick(.2)
	assert(before==mix.played)
	mix.toggle()
	await process_frame
	await process_frame
	field_test()
	print("Combat audio OK, played ",mix.played)
	mix.free()
	assert(AudioServer.bus_count==buses)
	quit()

func field_test():
	var grid:=PackedByteArray()
	var terrain:=PackedInt32Array()
	grid.resize(1600)
	terrain.resize(1600)
	var battle:=Mix.Battle.new(301,{"extent":320,"grid":grid,"elevation":terrain,"points":[[149,157,-1]],
		"entries":[[[0,50],[0,160],[0,302]],[[320,50],[320,160],[320,302]]]})
	battle.pilot=[false,false]
	center=Vector2(160,160)
	scale_factor=9.
	for side in 2:
		var group=battle.groups[side]
		group.size=4
		for n in 4:
			battle.spawn(group,[0,1,2,6][n],Vector2(140+40*side,140+12*n))
	var before:=mix.played
	mix.next.clear()
	fx.events.clear()
	var total:=0
	for i in 40:
		battle.step()
		var view:=preload("res://sim/frame_projection.gd").new().build(battle,true,{})
		total+=view.shots.size()
		fx.advance(Mix.Battle.DT)
		fx.queue_shots(view,0.)
		mix.update(self,false,fx.events,view)
	print("Live battle: ",total," volleys, ",mix.played-before," sounds")
	assert(total>0 and mix.played>before)
	check_catalog(battle.data.units)
	check_air()

func check_catalog(units:Array):
	var counts:={}
	var armed:=0
	var slots:=0
	var samples:={Mix.DISTANT.resource_path:true}
	center=Vector2.ZERO
	frame.air={"flak":[],"rounds":[],"effects":[]}
	fx.events.clear()
	for model in units:
		if not model.weapons.is_empty(): armed+=1
		for w in model.weapons:
			slots+=1
			var pair:=Mix.profile(w.kind,model.id)
			counts[pair[0]]=counts.get(pair[0],0)+1
			for cue in pair:
				assert(Mix.MIX.has(cue))
			# Exercise the same volley and first-impact boundaries as the viewer.
			for v in mix.voices: v.stop()
			mix.next.clear()
			mix.rotations.clear()
			fx.add([Vector2.LEFT,Vector2.RIGHT,w.kind,0,true,w.trace,0,false,
				w.get("blast",0.),Vector4(model.id,0,0,0)])
			var e=fx.events.back()
			tick(0.)
			assert(mix.rotations.get(pair[0])==1 and e.sounded==1)
			tick(e.flight)
			assert(mix.rotations.get(pair[1])==1 and e.sounded==3)
			fx.events.clear()
			if "--catalog" in OS.get_cmdline_user_args():
				print("SLOT|",model.era,"|",model.name,"|",w.name,"|",pair[0],"|",pair[1])
	for bank in Mix.MIX.values():
		for wav in bank[4]:
			assert(wav.get_length()>.08 and wav.mix_rate==32000 and not wav.stereo)
			samples[wav.resource_path]=true
	print("Catalog: ",armed," armed models, ",slots," slots, ",samples.size()," samples ",counts)
	assert(units.size()==preload("res://sim/eras.gd").TOTAL and slots>0)

func check_air():
	center=Vector2.ZERO
	scale_factor=16.
	for v in mix.voices: v.stop()
	mix.rotations.clear()
	mix.next.clear()
	frame.air.flak=[{"tick":frame.tick+1,"origin":Vector2.ZERO}]
	frame.air.rounds=[[Mix.Air.SAM,0,[],null,null,null,0.,Vector3.ZERO,-1,false],
		[Mix.Air.ROCKET,0,[],null,null,null,0.,Vector3.ZERO,-1,true]]
	frame.air.effects=[[Vector3.ZERO,.76,frame.tick+1,true]]
	frame.defcon={"nukes":[{"impact":frame.tick+1,"target":Vector2(3000,3000)}]}
	frame.tick+=1
	mix.update(self,false,[],frame)
	for cue in ["flak","sam","flyby","airburst","large"]: assert(mix.rotations.get(cue)==1)
	assert(not mix.rotations.has("tow"))
	var before:=mix.played
	mix.next.clear()
	mix.update(self,false,[],frame)
	for r in frame.air.rounds: r[6]=Mix.Battle.DT
	frame.tick+=1
	mix.update(self,false,[],frame)
	assert(mix.played==before)
