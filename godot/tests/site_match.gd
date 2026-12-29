extends "res://tests/economy_arena.gd"
var survey:=preload("res://tests/site_measure.gd").new()

func configure_policies(b:Battle,job:Dictionary) -> bool:
	return survey.configure(b,job)

func _init():
	var args:=OS.get_cmdline_user_args()
	var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var result:=play(job)
	if result.is_empty() or errors:
		quit(1)
		return
	result.merge(survey.result())
	result.team=job.team
	result.map=job.map
	var output:=FileAccess.open(args[1],FileAccess.WRITE)
	output.store_string(JSON.stringify(result))
	output.close()
	quit()
