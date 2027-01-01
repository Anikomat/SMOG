extends "res://tests/fire_selection_fit.gd"
## Final policy check on a separate, paired seed range. Pass the candidate
## path, report path, first seed and pair count after --.
func _init():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=4:
		quit(2)
		return
	arena()
	var installed:=b.weapons.selection.weights.duplicate()
	var candidate:=PackedFloat32Array(JSON.parse_string(FileAccess.get_file_as_string(args[0])).weights)
	var rows:=[]
	for i in int(args[3]):
		var seed_id:=int(args[2])+i
		var pair:=[seed_id]
		for policy in [installed,candidate]:
			var result:=evaluate(seed_id,2,policy,true)
			pair.append([result.objective,result.dealt,result.received,result.destroyed,result.lost,result.switches])
		rows.append(pair)
	var out:=FileAccess.open(args[1],FileAccess.WRITE)
	out.store_string(JSON.stringify(rows))
	out.close()
	print("FIRE AUDIT ",trials," trials")
	quit()
