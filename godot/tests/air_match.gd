extends SceneTree
# End-to-end smoke test. Both commanders start empty with the normal economy.
# No injected orders, spawns, contacts or damage. Evaluate real queues and AI.
const Session=preload("res://sim/session.gd")
const C=Session.Battle.Catalog
const Jet=Session.Battle.Airspace.Jet
var errors:=0

func check(ok:bool,what:String):
	if ok: return
	errors+=1
	if errors<=15: printerr("FAIL ",what)

func play(map_name:String,ticks:int):
	var key:="plains" if map_name=="valley" else map_name
	var cfg:=Session.Battle.Maps.load_map(Session.Battle.Maps.folder(key),true,false)
	if cfg.has("error") or cfg.map_id!=key:
		check(false,"invalid catalog map "+key)
		return
	var sim=Session.new(cfg)
	var b:Session.Battle=sim._battle
	var audit:bool="--trace" in OS.get_cmdline_user_args()
	var air=b.air
	check(b.living.is_empty() and air.flights.is_empty(),"empty start")
	check(air.director.available,"active policy")
	b.pilot=[true,true]
	var samples:=[]
	var peak:=0
	var era_masks:=[0,0]
	var types:=[0,0]
	var air_masks:=[0,0]
	var peak_planes:=0
	var fought:=[0,0]
	var orders:=[{},{}]
	var next_id:=0
	var reports:={}
	var echoes:=0
	for i in ticks:
		var start:=Time.get_ticks_usec()
		b.step()
		var frame:=sim._snapshot(true)
		samples.append((Time.get_ticks_usec()-start)*.001)
		peak=maxi(peak,b.living.size())
		var count:=0
		for v in b.living:
			if v.id<next_id: continue
			next_id=v.id+1
			era_masks[v.team]|=1<<v.model.era
			if v.aerial or v.defence: types[v.team]|=1<<(v.model.id-C.HIND)
		for f in air.flights:
			var t:int=f.team
			air_masks[t]|=1<<f.era
			if f.task: orders[t][f.task]=true
			for p in f.aircraft:
				if p.active: count+=1
				check(p.pos.is_finite() and p.rounds>=0 and p.rounds<=p.model.ordnance and p.fuel>=0.,"finite flight")
				if p.active:
					check(p.state not in [Jet.LOST,Jet.READY,Jet.SERVICE] and p.hp>0.,"sortie state")
					var limit:float=p.model.dash*C.Pace.MAP_PER_MPS*b.DT
					check(p.pos.distance_to(p.prev)<=limit+.001,"flight continuity")
					check(p.attacks()<=C.MAX_ATTACKS,"one pass per sortie")
		peak_planes=maxi(peak_planes,count)
		for t in 2:
			var s:Dictionary=air.stats[t]
			check(b.money[t]>=-.001,"no overdraft")
			fought[t]=s.air_shots+s.gun+s.sam+s.strikes
			check(air.crews[t].size()==s.bought,"crew accounting")
			check(s.launched-s.returned-s.lost>=0,"sortie accounting")
		for p in frame.air.planes:
			check(p.team==0 or air.flights[p.flight].aircraft[(-p.id-1)%C.FORMATION].seen>=b.time,"enemy hidden outside radar")
			check(not p.get("lingering",false),"no last report in the radar")
			if p.team: reports[p.id]=[p.pos,p.heading,p.alt,p.hp,b.time]
		for q in frame.air.echoes:
			echoes+=1
			var old:Array=reports.get(q.id,[])
			check(q.team==1 and q.lingering and q.sight==0. and not old.is_empty(),"echo is a past enemy contact")
			if old.is_empty(): continue
			check(q.tick>=b.time-6 and q.tick<b.time and q.tick==old[4],"echo expiry")
			check(q.pos==q.prev and q.pos==q.before and q.pos==old[0] and q.heading==old[1] and q.alt==old[2] and q.hp==old[3],"echo carries no new intelligence")
		if audit and b.time%100==1:
			for t in 2:
				var plan:Dictionary=b.economy.current(b,t)
				var income:float=b.money[t]+b.land_paid[t]+air.stats[t].spent
				for g in b.groups:
					if g.team==t: income+=g.spent
				var alive:=0
				for f in air.crews[t]: alive+=f.alive()
				print("budget ",t," @",b.time/5," cash ",floori(b.money[t])," allowance ",floori(plan.get("air",.22)*income-air.stats[t].spent)," % ",int(plan.get("air",.22)*100)," floor ",plan.get("floor",120)," flights ",air.crews[t].size()," aircraft ",alive," lost ",air.stats[t].lost," reload ",air.director.next_buy[t]-b.time," order ",air.director.offer(b,air,t))
		if b.time%1500==0: print("progress ",map_name," ",b.time," score ",b.scores," squads ",b.living.size()," flights ",air.flights.size())
		if b.winner>=0: break
	samples.sort()
	for t in 2:
		check(air.director.calls[t]>0 and air.director.purchases[t]>0 and air.director.orders[t]>0,"policy used")
		check(era_masks[t]==7,"three land eras")
		check(air.stats[t].launched>=2 and fought[t]>0,"real air contact")
		check(types[t]!=0,"ground attachments")
		if b.time>=1500:
			check(air.crews[t].size()>=2,"fighter procurement does not starve all other missions")
		var x:Dictionary=air.stats[t]
		var active:=0
		var fees:=0
		var alive:=0
		for f in air.crews[t]:
			fees+=f.aircraft[0].model.price
			alive+=f.alive()
			for jet in f.aircraft:
				if jet.active: active+=1
		check(x.launched==x.returned+x.lost+active,"planes tracked to end")
		check(x.spent==fees+x.refill_paid and alive+x.lost==x.bought*C.FORMATION+x.refits,"purchase and replacement ledger")
		var replaced:int=alive+x.lost-x.bought*C.FORMATION
		print("side ",t," eras mask ",era_masks[t],"/",air_masks[t]," attachments ",types[t]," missions ",orders[t].keys()," bought ",x.bought," launched ",x.launched," returned ",x.returned," lost ",x.lost," replaced ",replaced," air/AA/CAS ",[x.air_shots,x.gun,x.sam,x.strikes,x.assist])
	print("MATCH echoes ",echoes," ",map_name," ",b.time," ticks | squads max ",peak," planes max ",peak_planes," score ",b.scores," win ",b.winner," simulation + snapshot ms median %.2f p95 %.2f"%[samples[samples.size()/2],samples[floori(samples.size()*.95)]])

func _init():
	var args:=OS.get_cmdline_user_args()
	play(args[0] if args.size() else "valley",int(args[1]) if args.size()>1 else 1500)
	print("AIR MATCH errors ",errors)
	quit(int(errors>0))
