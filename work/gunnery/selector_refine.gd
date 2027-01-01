extends "res://tests/fire_selection_fit.gd"
## Each paired engagement exercises both sides, including during search.
## Fresh train, validation and test seeds for this pass.
func _init():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1:
		quit(2)
		return
	arena()
	learner.seed=43557001
	var installed:=b.weapons.selection.weights.duplicate()
	var center:=installed.duplicate()
	var candidates:=[installed]
	for epoch in 4:
		var pool:=[]
		for j in 8:
			var w:=center.duplicate()
			if j>0:
				for k in w.size():
					var sd:float=(Selector.UPPER[k]-Selector.LOWER[k])*.19*pow(.76,epoch)
					w[k]=snappedf(clampf(learner.randfn(center[k],sd),Selector.LOWER[k],Selector.UPPER[k]),.001)
			var score:=evaluate(43560000+epoch*100,64,w,true)
			pool.append({"w":w,"score":score.objective})
		pool.sort_custom(func(a,c):return a.score>c.score)
		for k in center.size():
			center[k]=(pool[0].w[k]+pool[1].w[k]+pool[2].w[k])/3.
		candidates.append(pool[0].w)
		candidates.append(center.duplicate())
	var results:=[]
	var best:=-INF
	var winner:=installed
	for w in candidates:
		var score:=evaluate(43562000,128,w,true)
		results.append({"weights":Array(w),"score":score})
		if w!=installed and score.objective>best:
			best=score.objective
			winner=w
	var rows:=[]
	for i in 480:
		var id:=43563000+i
		var pair:=[id]
		for w in [installed,winner]:
			var score:=evaluate(id,2,w,true)
			pair.append([score.objective,score.dealt,score.received,score.destroyed,score.lost,score.switches])
		rows.append(pair)
	for key in ["audit","report","fire_selection"]:
		var out:=FileAccess.open(args[0].path_join(key+".json"),FileAccess.WRITE)
		var data:Variant=rows
		if key=="report": data={"dev":results,"pass_dev":best>results[0].score.objective,"trials":trials}
		if key=="fire_selection": data={"schema":"fire-selection-1","weights":Array(winner)}
		out.store_string(JSON.stringify(data))
		out.close()
	print("PAIRED ",trials," trials")
	quit()
