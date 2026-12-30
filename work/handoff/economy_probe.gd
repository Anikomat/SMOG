extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Deploy=preload("res://sim/deployment.gd")
func _init():
	var args=OS.get_cmdline_user_args()
	var seed_id=int(args[2])
	var b=Battle.new(seed_id)
	b.set_starting_cash(int(args[0]))
	b.income=float(args[1])
	b.pilot=[true,true]
	print("config ",b.starting_cash," ",b.income," seed ",seed_id," size ",b.map.extent)
	for pair in [[0,0],[3,7],[6,3],[7,6]]:
		var ids=Deploy.CORE[pair[0]]+Deploy.SUPPORT[pair[1]]
		print("pack ",pair," ",ids," $",b.cost(ids))
	var gross=0.
	var hot=0
	var first=-1
	var peak=0.
	var mins=[INF,INF]
	var saved=[0,0]
	for tick in 1500:
		if b.heat>0.0 and first<0: first=tick
		if b.heat>=.95: hot+=1
		peak=maxf(peak,b.heat)
		gross+=(180+1080*b.heat)*b.income/300.
		b.step()
		for t in 2:
			mins[t]=minf(mins[t],b.money[t])
			if b.money[t]>=b.cost(Deploy.CORE[3]+Deploy.SUPPORT[7]): saved[t]+=1
		if (tick+1)%300==0:
			var frontline=[0,0]
			var queue=[0,0]
			var active=[0,0]
			var ret=[0,0]
			for g in b.groups:
				if not g.alive: continue
				active[g.team]+=1
				if g.retreat: ret[g.team]+=1
				queue[g.team]+=g.queue.size()
				for u in g.units:
					if u.state==0 and not g.retreat: frontline[g.team]+=1
			print("sample ",JSON.stringify({"tick":tick+1,"heat":b.heat,"gross":gross,"high":hot,"onset":first,"peak":peak,"cash":b.money,"ground":b.land_paid,"rebuy":b.replacements_paid,"air":[b.air.stats[0].spent,b.air.stats[1].spent],"front":frontline,"queue":queue,"active":active,"rout":ret,"scores":b.scores,"canbuy":saved}))
	quit()
