	var frames:=[]
	var speed:=PackedFloat64Array()
	speed.resize(g.size)
	var brakes:=0
	var stops:=0
	var names:=[]
	for u in g.units: names.append(u.model.name)
	for t in range(-1,STEPS):
		if t>=0: tick(b)
		var row:=[]
		var meters:=0.
		var events:=0
		for i in g.size:
			var u:=g.units[i]
			var v:=u.pos.distance_to(u.prev)/Battle.DT
			if t>=25:
				if v<.05 and speed[i]>=.05: stops+=1
				if speed[i]-v>1.:
					brakes+=1
					events+=1
			speed[i]=v
			row.append([roundi((u.pos.x-165.)*20.),roundi((u.pos.y-500.)*20.),roundi(v*72.)])
			meters+=(u.pos.x-start[i].x)*2./g.size
		frames.append([row,stops,brakes,roundi(meters*10.),events])
	cases[label]={"names":names,"frames":frames,"stops":stops,"brakes":brakes}

var cases:={}
func _init():
	run("front",Battle.ADVANCE,1,[2,1,8,2,3,2])
	run("lane",Battle.MOVE,1,[10,3,8,2,3])
	var f:=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
	f.store_string(JSON.stringify(cases))
	f.close()
	quit()
