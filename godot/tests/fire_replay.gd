extends "res://tests/fire_drill.gd"
# Re-create the test opportunities from seeds. Use unrounded sensor values,
# a fresh Godot network and the complete movement, aim and damage path.
class LiveDecision extends Sampler:
	var brain
	func decide(features:PackedFloat32Array,u,v,slot:int,person:int) -> int:
		action=brain.fire_pace.predict(brain,features)
		return super.decide(features,u,v,slot,person)

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2:
		quit(2)
		return
	var observer:=LiveDecision.new()
	sampler=observer
	create_field()
	observer.brain=b.tactics
	var net=b.tactics.fire_pace
	if net.layers.size()!=6:
		quit(3)
		return
	var cases:Array=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var results:=[]
	var errors:=0
	for trial in cases:
		var key:=int(trial[0])
		var r:=play(key,0)
		if r.is_empty() or sampler.trigger<0:
			errors+=1
			continue
		var act:=sampler.action
		if act==Controller.STOP and sampler.x[23]>.5: errors+=1
		results.append([key,act,r])
	var f:=FileAccess.open(args[1],FileAccess.WRITE)
	f.store_string(JSON.stringify(results))
	f.close()
	print("REPLAY ",results.size()," decisions ",net.calls," errors ",errors)
	observer.brain=null
	quit(int(errors!=0 or results.size()!=cases.size()))
