extends "../mixed_command/ai_window.gd"
## Run outside the extracted package. All res:// paths resolve inside Play.exe.
## One process checks every packaged map and one actual squad decision.
const Kernel=preload("res://sim/compute.gd")

func _init():
	if not Kernel.enabled or B.Infantry.defaults.size()!=3 or B.FieldPolicy.defaults.size()!=3:
		push_error("Missing native engine or trained infantry policy")
		quit(1)
		return
	var visited:={}
	for item in B.Maps.presets:
		var id:String=item.id
		var cfg:=B.Maps.load_map(B.Maps.folder(id),true,true)
		if cfg.get("map_id","")!=id or visited.has(id):
			push_error("Invalid map "+id+" "+str(cfg.get("error","")))
			quit(1)
			return
		var b:=B.new(cfg.seed,cfg)
		if id=="freight":
			setup_ai(b)
			for t in STEPS: step_ai(b)
			print("WATCH ",landed," ",in_at," ",first.get(foot.id,-1)," ",out_at," ",hits_inside," ",moved_after_exit)
			if not success():
				push_error("Packaged infantry did not complete the watch")
				quit(1)
				return
		else:
			b.pilot=[true,true]
			for t in 20: b.step()
		visited[id]=true
		print("MAP ",id," ",b.time)
	if visited.size()<8 or not visited.has("freight") or not visited.has("moscow"):
		quit(1)
		return
	print("PACKAGE OK ",visited.size())
	quit()
