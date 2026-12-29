extends "res://tests/tempo_duel.gd"
# Keep both teams on the current physics, maps, budgets and AI. An explicit
# trial can also load two bundles. Only change the shot decision on one side.
var pace
class Recorder:
	var counts:=[{},{}]
	func shot(_b,u,_v,i:int,person:int,retained:float,chance:float,hit:bool):
		if u.model.k>3 or u.aerial or u.defence: return
		var side:Dictionary=counts[u.team]
		var key:=str(u.model.k)
		if not side.has(key): side[key]={"shots":0,"hits":0,"moving":0,"retained":0.,"expected":0.,"moving_hits":0,"rounds":{}}
		var row:Dictionary=side[key]
		var moving:bool=u.drive_load.x>.08 if person<0 else u.people.pos[person].distance_squared_to(u.people.prev[person])>=.012
		row.moving+=int(moving)
		row.moving_hits+=int(moving and hit)
		row.shots+=1
		row.hits+=int(hit)
		row.expected+=chance
		row.retained+=retained
		var kind:String=u.model.weapons[i].kind
		row.rounds[kind]=int(row.rounds.get(kind,0))+1
var tracker:=Recorder.new()

func configure_policies(b:Battle,job:Dictionary) -> bool:
	if job.has("teams") and not super.configure_policies(b,job): return false
	pace=b.tactics.fire_pace
	if b.tactics.enabled!=[true,true]: return false
	if job.has("path"):
		if not pace.load_model(job.path): return false
		pace.enabled=[true,true]
	elif pace.enabled!=[true,true] or pace.layers.size()!=6:
		return false
	if not job.get("both",false): pace.enabled[1-int(job.team)]=false
	b.weapons.recorder=tracker
	return true

func _init():
	var args:=OS.get_cmdline_user_args()
	var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var result:=play(job)
	if result.is_empty() or errors:
		quit(1)
		return
	result.merge({"run":pace.run,"calls":pace.calls,"choices":pace.choices,"direct":tracker.counts,
		"team":job.team,"map":job.map})
	var output:=FileAccess.open(args[1],FileAccess.WRITE)
	output.store_string(JSON.stringify(result))
	output.close()
	quit(0)
