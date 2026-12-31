extends Node
## Playback consumes only the viewer's projected shots. No simulation RNG or unit lookups.
const Hud=preload("res://view/hud_layout.gd")
const Battle=preload("res://sim/battle.gd")
const Air=preload("res://sim/air_combat.gd")
const DISTANT=preload("res://assets/combat/distant.wav")
# In playback priority order. Near dB, overview loss, spacing ms, voice cap, field takes.
const MIX={
	"large":[-8,7,1200,1,[preload("res://assets/combat/large.wav")]],
	"blast":[-12,10,160,5,[preload("res://assets/combat/blast.wav"),preload("res://assets/combat/blast_alt.wav")]],
	"tank":[-10,11,125,4,[preload("res://assets/combat/tank.wav"),preload("res://assets/combat/tank_alt.wav")]],
	"heavygun":[-10,8,210,2,[preload("res://assets/combat/heavygun.wav")]],
	"gun":[-12,9,170,3,[preload("res://assets/combat/gun.wav")]],
	"howitzer":[-16,12,165,2,[preload("res://assets/combat/howitzer.wav"),preload("res://assets/combat/howitzer_alt.wav")]],
	"light":[-16,15,155,2,[preload("res://assets/combat/light.wav")]],
	"tow":[-19,15,220,2,[preload("res://assets/combat/tow.wav"),preload("res://assets/combat/tow_alt.wav")]],
	"sam":[-13,14,200,2,[preload("res://assets/combat/sam.wav"),preload("res://assets/combat/sam_alt.wav")]],
	"rocket":[-13,16,130,3,[preload("res://assets/combat/rocket.wav"),preload("res://assets/combat/rocket_alt.wav")]],
	"flak":[-21,17,150,2,[preload("res://assets/combat/flak.wav")]],
	"auto":[-15,18,155,3,[preload("res://assets/combat/auto.wav"),preload("res://assets/combat/auto_alt.wav")]],
	"burst":[-18,20,105,3,[preload("res://assets/combat/burst.wav"),preload("res://assets/combat/burst_alt.wav")]],
	"airburst":[-16,19,120,2,[preload("res://assets/combat/airburst.wav")]],
	"flyby":[-23,10,1850,1,[preload("res://assets/combat/flyby.wav")]],
	"heavy":[-18,19,170,3,[preload("res://assets/combat/heavy.wav"),preload("res://assets/combat/heavy_alt.wav")]],
	"coax":[-16,23,140,3,[preload("res://assets/combat/coax.wav"),preload("res://assets/combat/coax_alt.wav")]],
	"mg":[-16,23,140,4,[preload("res://assets/combat/mg.wav"),preload("res://assets/combat/mg_alt.wav")]],
	"rifle":[-15,28,115,4,[preload("res://assets/combat/rifle.wav"),preload("res://assets/combat/rifle_alt.wav")]],
	"hit":[-18,32,82,3,[preload("res://assets/combat/hit.wav"),preload("res://assets/combat/hit_alt.wav")]]
}
# A volley represents a short burst. Sample rotation is local to each sound family.
const WEAPONS={
	"rifle":["rifle","hit"],"mg":["mg","hit"],"hmg":["heavy","hit"],
	"auto":["auto","burst"],"light":["light","burst"],"cannon":["tank","blast"],
	"shell":["gun","blast"],"rocket":["rocket","burst"],"missile":["tow","blast"]
}

static func profile(kind:String,model:int)->Array:
	# The renderer publishes the base chassis ID in geometry.x, independent of era.
	match kind:
		"mg":
			if model>=0 and model not in [0,6,7]: return ["coax","hit"]
		"auto":
			if model in [18,19]: return ["flak","burst"]
		"shell":
			if model==14: return ["howitzer","blast"]
			if model==15: return ["heavygun","blast"]
		"missile":
			if model==20: return ["sam","airburst"]
	return WEAPONS[kind]

const LIMIT=24
static var muted:=false
var voices:Array[AudioStreamPlayer2D]=[]
var buses:Array[StringName]=[]
var next:={}
var rotations:={}
var channels:={}
var candidates:={}
var played:=0
var last_tick:=-1

func bus(label:String,send:StringName)->int:
	var i:=AudioServer.bus_count
	AudioServer.add_bus()
	var id:=StringName("SMOG %s %s"%[get_instance_id(),label])
	AudioServer.set_bus_name(i,id)
	AudioServer.set_bus_send(i,send)
	buses.append(id)
	return i

func _ready():
	var master:=bus("Combat",&"Master")
	var limiter:=AudioEffectLimiter.new()
	limiter.ceiling_db=-2.
	limiter.threshold_db=-3.
	AudioServer.add_bus_effect(master,limiter)
	AudioServer.set_bus_mute(master,muted)
	for layer in 3:
		var i:=bus(["Near","Mid","Far"][layer],buses[0])
		if layer>0:
			var low:=AudioEffectLowPassFilter.new()
			low.cutoff_hz=4900. if layer==1 else 1550.
			low.resonance=.15
			AudioServer.add_bus_effect(i,low)
		var room:=AudioEffectReverb.new()
		room.room_size=[.46,.67,.81][layer]
		room.predelay_msec=[38.,64.,91.][layer]
		room.damping=.65
		room.wet=[.09,.18,.29][layer]
		room.dry=[1.,.92,.82][layer]
		AudioServer.add_bus_effect(i,room)
	for i in LIMIT:
		var player:=AudioStreamPlayer2D.new()
		player.max_distance=1000000.
		player.panning_strength=1.25
		add_child(player)
		voices.append(player)

func _exit_tree():
	for v in voices: v.stop()
	for i in range(buses.size()-1,-1,-1):
		var idx:=AudioServer.get_bus_index(buses[i])
		if idx>0: AudioServer.remove_bus(idx)

func toggle()->bool:
	muted=not muted
	AudioServer.set_bus_mute(AudioServer.get_bus_index(buses[0]),muted)
	if muted:
		for v in voices: v.stop()
	return muted

func offer(f,overview:bool,p:Vector2,id:String,pitch:=1.):
	if muted: return
	var offset:Vector2=f.screen(p)-Hud.VIEW.get_center()
	var radius:float=(offset/(Hud.VIEW.size*.5)).length()
	var mix:Array=MIX[id]
	if id=="large": radius=minf(radius,1.)
	if radius>3. or (radius>1.5 and mix[1]>21.): return
	var height:=clampf(log(16./f.scale_factor)/log(100.),0.,1.)
	var distance:=clampf(height+.24*radius,0.,1.)
	if overview: distance=1.
	var db:float=mix[0]-mix[1]*distance-13.*maxf(0.,radius-.65)
	if overview: db-=10.
	if db< -43. or (candidates.has(id) and candidates[id][0]>=db): return
	var layer:=0 if distance<.34 else (1 if distance<.76 else 2)
	var pan:=clampf(offset.x/Hud.VIEW.size.x,-.51,.51)
	candidates[id]=[db,layer,pan,pitch]

func update(f,overview:bool,events:Array,frame:Dictionary):
	for e in events:
		if e.age<0. or e.sounded==3: continue
		var sounds:=profile(e.kind,int(e.geometry.x))
		if not (e.sounded&1):
			e.sounded|=1
			offer(f,overview,e.source,sounds[0])
		if e.age>=e.flight and not (e.sounded&2):
			e.sounded|=2
			offer(f,overview,e.target,sounds[1],.89 if e.kind=="shell" else 1.)
	if frame.tick!=last_tick:
		last_tick=frame.tick
		for salvo in frame.air.flak:
			if salvo.tick==last_tick: offer(f,overview,salvo.origin,"flak")
		for r in frame.air.rounds:
			# travel() keeps age at zero for the launch tick only. Never replay
			# retained trajectories, or announce a previously unseen launcher.
			if r[6]!=0. or r[8]>=0: continue
			var origin:=Vector2(r[7].x,r[7].y)
			if r[0]==Air.ROCKET: offer(f,overview,origin,"flyby")
			if not r[9]:
				offer(f,overview,origin,"tow" if r[0]==Air.ROCKET else "sam")
		for hit in frame.air.effects:
			if hit[2]==last_tick:
				offer(f,overview,Vector2(hit[0].x,hit[0].y),"blast" if hit[1]>=1.5 else "airburst")
		for strike in frame.get("defcon",{}).get("nukes",[]):
			if strike.impact==last_tick: offer(f,overview,strike.target,"large")
	if candidates.is_empty(): return
	var now:=Time.get_ticks_msec()
	for id in MIX:
		if not candidates.has(id) or now<next.get(id,0): continue
		var free:AudioStreamPlayer2D
		var count:=0
		for v in voices:
			if not v.playing:
				free=v
			elif channels.get(v)==id: count+=1
		if not free and id=="large" and count==0:
			# A strategic impact must remain audible even at the voice limit.
			free=voices[0]
			for v in voices:
				if v.volume_db<free.volume_db: free=v
			free.stop()
		if not free or count>=MIX[id][3]: continue
		var cue:Array=candidates[id]
		var takes:Array=MIX[id][4]
		var index:int=rotations.get(id,0)
		free.stream=DISTANT if id=="tank" and cue[1]==2 else takes[index%takes.size()]
		rotations[id]=index+1
		channels[free]=id
		free.volume_db=cue[0]
		free.bus=buses[1+cue[1]]
		free.position=Hud.WINDOW*Vector2(.5+cue[2],.5)
		free.pitch_scale=cue[3]*(.98+.004*((played*7)%11))
		free.play()
		next[id]=now+MIX[id][2]
		played+=1
	candidates.clear()
