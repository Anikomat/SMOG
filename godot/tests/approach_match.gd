extends "res://tests/economy_arena.gd"
# Use normal budgets, air, captures, reinforcements and command policies.
# One side gets the candidate before the first deployment.
var policy
func configure_policies(b:Battle,job:Dictionary) -> bool:
	policy=b.tactics.approach
	if job.variant=="active":
		if not (policy.enabled==[true,true] and policy.relay==[true,true] and policy.escort==[true,true] and policy.secure==[true,true] and policy.layers.size()==6):
			push_error("Default movement policy is incomplete")
	else:
		policy.configure(job.variant,job.get("model_path",""))
	var control:int=1-int(job.team)
	policy.enabled[control]=false
	policy.relay[control]=false
	policy.escort[control]=false
	policy.secure[control]=false
	if job.get("control","")=="relay": policy.relay[control]=true
	return true

func _init():
	var args:=OS.get_cmdline_user_args()
	var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var result:=play(job)
	result.merge(policy.audit())
	result.team=job.team
	result.map=job.map
	var output:=FileAccess.open(args[1],FileAccess.WRITE)
	output.store_string(JSON.stringify(result))
	output.close()
	quit(int(errors>0))
