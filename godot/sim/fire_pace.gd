extends RefCounted
const Pace=preload("res://sim/pace.gd")

# Only consulted on a ready, aligned shot while moving. Predict two returns
# relative to firing now. No world coordinates, scenario IDs or future outcomes.
const Stability=preload("res://sim/stability.gd")
const Ballistics=preload("res://sim/ballistics.gd")
const PATH:="res://assets/mobile_fire.json"
const SHAPE:=[32,16,12,2]
const FEATURES:=[
	"foot","mech","tank","scout","rifle","mg","auto","gun","rocket","missile",
	"pitch_damping","yaw_damping","speed","bounce","yaw","sight","retention","range","target_motion",
	"health","under_fire","ammo","remaining","column","cycle","matchup","still_accuracy","roughness",
	"alignment","cover","lag_or_heavy","soft"]
enum { ROLL, SLOW, STOP }
const WAIT:=[0,2,3]
const CREEP:=.46
const EMPTY:=Vector4i(-100,0,-1,-1)
var enabled:=[false,false]
var layers:=[]
var h:=PackedFloat32Array()
var z:=PackedFloat32Array()
var value:=PackedFloat32Array()
var calls:=[0,0]
var choices:=[[0,0,0],[0,0,0]]
var margin:=0.
var run:=""
var observer # Optional, local training and paired tests only.

func _init():
	h.resize(SHAPE[1])
	z.resize(SHAPE[2])
	value.resize(SHAPE[3])
	if "--no-fire-pace" not in OS.get_cmdline_user_args() and FileAccess.file_exists(PATH):
		if load_model(PATH): enabled=[true,true]
		else: push_warning("Invalid mobile fire checkpoint. Keeping normal fire control.")

func load_model(path:String) -> bool:
	if not FileAccess.file_exists(path): return false
	var cfg=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not cfg is Dictionary or cfg.get("schema")!="fire_pace1": return false
	# Reject a network exported for different sensor ordering even if it fits.
	if cfg.get("features")!=FEATURES: return false
	var shape=cfg.get("shape")
	if not shape is Array or shape.size()!=SHAPE.size(): return false
	for i in SHAPE.size():
		if shape[i]!=SHAPE[i]: return false
	var stack=cfg.get("layers")
	if not stack is Array or stack.size()!=3: return false
	var limit=cfg.get("margin")
	if not (limit is float or limit is int) or not is_finite(limit) or limit<0. or limit>1.: return false
	var params:=[]
	for i in 3:
		if not stack[i] is Dictionary: return false
		for key in ["w","b"]:
			var row=stack[i].get(key)
			if not row is Array or row.size()!=SHAPE[i+1]*(SHAPE[i] if key=="w" else 1): return false
			for n in row:
				if not (n is float or n is int) or not is_finite(n) or absf(n)>100: return false
			params.append(PackedFloat32Array(row))
	layers=params
	margin=limit
	run=str(cfg.get("run",""))
	return true

static func inputs(b,u,v,w:Dictionary,person:int,aim:Vector2,travel:bool) -> PackedFloat32Array:
	var foot:=person>=0
	var pos:Vector2=u.people.pos[person] if foot else u.pos
	var d:=pos.distance_to(aim)
	var move:=Stability.load_at(u,person)
	var ratio:=Stability.retention(w,move,d)
	var surface:=Stability.roughness(b.map,pos)
	var towards:Vector2=u.goals[u.leg]-u.pos
	var target_speed:=Stability.target_factor(v,pos,aim)
	var x:=PackedFloat32Array([
		0,0,0,0, # foot, mechanized, tank, scout
		0,0,0,0,0,0, # rifle, MG, autocannon, main gun, rocket, guided missile
		w.damping.x,w.damping.y,
		move.x/1.55,move.y/2.5,move.z/1.2,move.w/1.35,
		ratio,d/w.range,(1.-target_speed)/.28,u.hp/u.model.hp,
		float(u.response>=b.time),u.ammo_level()*.01,minf(1.,towards.length()/90.),float(travel),
		minf(1.,w.cycle/6.),w.vs[v.protection]*.5,Ballistics.accuracy(w,d),surface/1.8,
		absf(towards.normalized().dot(pos.direction_to(aim))),b.map.cover_at(b.map.index(pos)),
		clampf(pos.distance_to(u.pos)/16.,0.,1.) if foot else float(v.protection==2),
		float(v.people.foot)])
	x[int(u.model.k)]=1.
	match w.kind:
		"rifle": x[4]=1.
		"mg","hmg": x[5]=1.
		"auto": x[6]=1.
		"cannon","light": x[7]=1.
		"rocket": x[8]=1.
		"missile": x[9]=1.
	return x

func predict(brain,x:PackedFloat32Array) -> int:
	brain.dense(x,h,layers[0],layers[1])
	brain.dense(h,z,layers[2],layers[3])
	brain.dense(z,value,layers[4],layers[5],true)
	if x[23]==0. and value[1]>maxf(margin,value[0]): return STOP
	return SLOW if value[0]>margin else ROLL

# A window stores the release tick, motion choice, visible target and slot.
# On the release tick, that shot is still made at the selected speed.
func defer_shot(b,u,v,slot:int,person:int,aim:Vector2) -> bool:
	var team:int=u.team
	if not enabled[team] or u.aerial or u.defence or u.model.k>3: return false
	var now:int=b.time
	var g=b.groups[u.group]
	var travel:bool=g.mode==b.COLUMN
	if (not travel and g.mode!=b.ADVANCE) or g.retreat or u.state!=0 or u.avoid_until>now or u.leg>=u.goals.size(): return false
	var foot:=person>=0
	var order:Vector4i=u.people.fire_windows[person] if foot else u.fire_window
	# Never chain a position hold onto a slow/stop window for the same shot.
	if now>order.x and u.fire_site and u.fire_site.member==person and u.fire_site.slot==slot and u.fire_site.stop:
		var origin:Vector2=u.people.pos[person] if foot else u.pos
		var step:float=Pace.foot_step(b,u,origin) if foot else u.model.step_speed
		if u.fire_site.waiting(now,v,slot,person,origin,step): return true
		if u.fire_site.wait_from>=0 and u.fire_site.target.get_ref()==v: return false
	if now<=order.x+7:
		if now<order.x and order.z!=v.id and (foot or slot==order.w):
			# A contact was lost or replaced. Do not wait on its old solution.
			if foot: u.people.fire_windows[person]=EMPTY
			else: u.fire_window=EMPTY
			return false
		return now<order.x and order.w==slot
	if foot:
		if u.people.pos[person].distance_squared_to(u.people.prev[person])<.012 or u.people.pos[person].distance_squared_to(u.pos)>196.: return false
	elif not u.moving or u.drive_load.x<.08 or u.covering_ally>=0: return false
	var w:Dictionary=u.model.weapons[slot]
	var x:=inputs(b,u,v,w,person,aim,travel)
	var action:int=observer.decide(x,u,v,slot,person) if observer!=null else predict(b.tactics,x)
	# Preserve column flow even under an experimental policy.
	if travel and action==STOP: action=SLOW
	calls[team]+=1
	choices[team][action]+=1
	var window:=Vector4i(now+WAIT[action],action,v.id,slot)
	if foot: u.people.fire_windows[person]=window
	else: u.fire_window=window
	return action!=ROLL
