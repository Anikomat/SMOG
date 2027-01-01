	var frames:=[]
	var p:=b.points[0]
	var fleet:=b.living.duplicate()
	var strike:=b.support.nukes[1]
	var warning:=240
	var peak:=0
	for t in 287:
		if t>0:
			b.step()
			if b.time%5==0: ledger.sample(b)
			if b.owner[0]==0 and captured<0: captured=b.time
		if t==warning: check(b.support.request(b,1,"nuclear",p),"public warning")
		var pins:=[]
		var units:=[]
		var count:=0
		for u in fleet:
			units.append([roundi((u.pos.x-p.x)*20.),roundi((u.pos.y-p.y)*20.),int(u.hp>0.)])
		for g in b.groups:
			if g.id<2 or g.team!=0: continue
			var pos:=g.capture_position()
			if pos.is_finite():
				var inside:=int(pos.distance_to(p)<=b.ranges.point)
				pins.append([roundi((pos.x-p.x)*20.),roundi((pos.y-p.y)*20.),inside])
				count+=inside
			else: pins.append(null)
		peak=maxi(peak,count)
		frames.append([units,pins,count,b.owner[0],b.point_masks[0],b.living.size()])
		if b.winner>=0: break
	return {"frames":frames,"capture":captured,"peak":peak,"warning":warning,"impact":strike.impact,
		"destroyed":strike.impact_losses[0],"initial":before,"radius":2*b.ranges.point,"edge":2*b.ranges.edge,
		"score":snappedf(ledger.results()[0].penalty,.0001)}

func _init():
	var cases:=[trial(false),trial(true)]
	var f:=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
	f.store_string(JSON.stringify(cases))
	f.close()
	quit(int(failures>0))
