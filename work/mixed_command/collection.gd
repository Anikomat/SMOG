extends SceneTree
## Accept a single legacy command line or a batch of the same commands.
## Each job constructs its own Battle. Do not start a child game per job.
var collection_lease:=preload("lease.gd").new()

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():
		quit(2)
		return
	if args[0]=="--batch":
		var number:=0
		for row in args.slice(1):
			if row.begins_with("--"): continue
			if not collection_lease.active(): quit(1);return
			print("JOB ",number)
			run_job(row.split(","))
			number+=1
		quit(0 if number>0 and collection_lease.active() else 2)
	else:
		run_job(args)
		quit(1 if collection_lease.stopped else 0)

func run_job(_args:PackedStringArray):
	push_error("Choose a concrete mixed-command experiment")
