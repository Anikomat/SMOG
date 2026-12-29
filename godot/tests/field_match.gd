extends "res://tests/economy_arena.gd"

# Only the candidate side gains the position network. Both teams play with
# the normal deployment, air, economic and command policies on the larger map.
var model
func configure_policies(b:Battle,job:Dictionary) -> bool:
	model=b.tactics.siting
	model.enabled=[job.team==0,job.team==1]
	return model.load_model(job.model)

func _init():
	var args:=OS.get_cmdline_user_args()
	var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var result:=play(job)
	result.calls=model.calls
	result.changed=model.changed
	result.team=job.team
	result.map=job.map
	var output:=FileAccess.open(args[1],FileAccess.WRITE)
	output.store_string(JSON.stringify(result))
	output.close()
	quit(int(errors>0))