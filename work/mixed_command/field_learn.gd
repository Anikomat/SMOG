extends SceneTree
## Normal opening, including both economies, support, air and the normal
## victory conditions. Only this observer samples feasible alternatives.
const B=preload("res://sim/battle.gd")
const MAPS:=["freight","moscow","west","crossing","lake","basin","plains","four_lakes"]

class Trial extends "res://sim/field_policy.gd":
	const HORIZON:={"gate":2400,"mission":1900,"window":450}
	const INTERVAL:={"gate":0,"mission":300,"window":120}
	var rng:=RandomNumberGenerator.new()
	var pending:=[]
	var proposed:=[]
	var unpaid:=0
	var history:={}
	var due:={}
	var passing:={}
	var orders:={}
	var shifts:={}
	var rows:=[]
	var samples:={"gate":0,"mission":0,"window":0}
	var total:=0
	var fired:=0
	var indoors:=0

	func _init(value:int):
		weights={}
		observing=true
		rng.seed=value

	# Sampling is independent of the match RNG. The behaviour probabilities
	# are stored for *all* alternatives. Declining a post lasts long enough
	# for the squad to pass it instead of retrying every 1.2 seconds.
	func select(b,head:String,group:int,team:int,ids:Array,options:Array,prior:PackedFloat32Array) -> int:
		var key:=head+str(group)
		if b.time<due.get(key,-1):
			if head=="window" and passing.get(key,false): return ids.find(-1)
			return 0
		due[key]=b.time+INTERVAL[head]
		var prob:=[]
		var features:=[]
		var weight:=0.
		for i in options.size():
			assert(options[i].size()==WIDTHS[head])
			features.append(Array(options[i]))
			var value:=exp(prior[i]-prior[0])
			weight+=value
			prob.append(value)
		var choice:=prob.size()-1
		var draw:=rng.randf()
		for i in prob.size():
			prob[i]=.8*prob[i]/weight+.2/prob.size()
			draw-=prob[i]
			if choice==prob.size()-1 and draw<0.: choice=i
		if head=="window": passing[key]=ids[choice]<0
		var focus:int=maxi(ids[0],ids[1]) if head=="window" else -1
		var sample:={"head":head,"tick":b.time,"group":group,"team":team,"ids":ids,
			"features":features,"prior":Array(prior),"prob":prob,"choice":choice,
			"focus":focus,"scores":b.scores.duplicate(),"switches":shifts.get(group,0)}
		proposed.append(sample)
		samples[head]+=1
		return choice

	# The formation planner may save for a later purchase *after* the
	# gate has been proposed. Its future group ID is not a receipt. Match
	# the real, fully paid transaction on this very tick and side.
	func confirm(b):
		for a in proposed:
			var selected:int=a.ids[a.choice]
			if a.head=="gate":
				var events:Array=b.deployment[a.team].events
				var paid:=false
				for j in range(events.size()-1,-1,-1):
					var event:Array=events[j]
					if event[0]<a.tick: break
					if event[0]!=a.tick or event[1]!=a.team or event[2]!=selected or event[3]!=0 or event[6]<=0 or event[8]!=a.group: continue
					paid=true
					break
				if not paid:
					unpaid+=1
					continue
			if a.group<0 or a.group>=b.groups.size() or b.groups[a.group].team!=a.team:
				push_error("Unmatched field decision")
				continue
			if a.head=="mission":
				# A proposal can be deferred by order persistence. Keep the
				# treatment assigned to the actor, and report actual adoption.
				var g=b.groups[a.group]
				a.adopted=g.objective==selected and g.order_id==g.plan_order
			pending.append(a)
		proposed.clear()

	func record(u,tick:int):
		if history.has(u.id): return
		history[u.id]={"unit":u,"born":tick,"last":tick,"fire":-1,"hit":-1,"room":-1,
			"inside":-1,"entered":-1,"first":-1,"depart":-1,"close":-1,"active":-1,"drop":-1,"mounted":false}
		total+=1

	func shot(b,u,_v,_slot,person,_retained,_chance,success):
		if person<0 or not u.people.foot or u.model.id==7: return
		record(u,b.time)
		var row:Dictionary=history[u.id]
		if row.first<0:
			row.first=b.time
			fired+=1
		row.fire=b.time
		if success: row.hit=b.time
		if u.garrison>=0:
			if row.room<0: indoors+=1
			row.room=b.time
			if success: row.inside=b.time

	# Movement and arrival are supporting signals, never substitutes for
	# actual fire events. Sample only contacts already known to the side.
	func observe(b):
		if not proposed.is_empty(): confirm(b)
		for u in b.living:
			if not u.people.foot or u.model.id==7: continue
			record(u,b.time)
			var row:Dictionary=history[u.id]
			row.last=b.time
			if row.depart<0 and u.pos.distance_squared_to(b.groups[u.group].entry)>=80.*80.:
				row.depart=b.time
			var aboard:bool=u.embarked() or u.riding_car()
			if row.mounted and not aboard: row.drop=b.time
			row.mounted=aboard
			if b.time%25 or u.staging or u.state: continue
			var g=b.groups[u.group]
			if g.retreat or g.disbanding: continue
			if u.pos.distance_squared_to(g.entry)>110.*110.: row.active=b.time
			if u.embarked() or u.riding_car(): continue
			for i in b.points.size():
				if b.point_masks[i] and b.sectors.contains(i,u.pos-b.points[i]):
					row.entered=b.time
					break
			if proximity(contacts(b,u.team),u.pos,minf(u.model.directRange,340.))>0.: row.close=b.time
		if b.time%20==1:
			for g in b.groups:
				if not g.alive or g.retreat or g.disbanding or g.objective<0 or g.plan_order!=g.order_id:
					orders.erase(g.id)
					continue
				var job:=[g.objective,g.plan_screen.is_finite()]
				if orders.has(g.id) and orders[g.id]!=job: shifts[g.id]=shifts.get(g.id,0)+1
				orders[g.id]=job
		if b.time%5==0: settle(b,false)

	func settle(b,all:bool):
		var keep:=[]
		for a in pending:
			var age:int=b.time-a.tick
			if age<HORIZON[a.head] and not all:
				keep.append(a)
				continue
			# Do not label a late arrival as an unproductive full march.
			if age<(215 if a.head=="window" else 850): continue
			var n:=0
			var outcomes:={"first":0.,"fire":0.,"hit":0.,"room":0.,"inside":0.,"close":0.,
				"entered":0.,"active":0.,"drop":0.,"alive":0.,"lost":0.,"early":0.,
				"depart":0.,"first_away":0.,"lost_waiting":0.}
			for r in history.values():
				var u=r.unit
				if u.team!=a.team or u.group!=a.group or r.last<a.tick-1: continue
				if a.head=="gate":
					# Include later replacement waves from the same entrance.
					# Require 100 s of *available* follow-up, including losses.
					if r.born<a.tick or r.born>b.time-500: continue
					if r.depart>=a.tick:
						outcomes.depart+=1.
						if r.first>=r.depart: outcomes.first_away+=1.
					elif u.people.alive<=0 and r.fire<a.tick:
						outcomes.lost_waiting+=1.
				elif r.born>a.tick+600: continue
				if a.focus>=0 and u.id!=a.focus: continue
				n+=1
				for k in ["first","fire","hit","room","inside","close","entered","active","drop"]:
					if r[k]>=a.tick: outcomes[k]+=1.
				if r.first>=a.tick: outcomes.early+=maxf(0.,1.-float(r.first-a.tick)/HORIZON[a.head])
				outcomes.alive+=float(u.people.alive)/maxi(1,u.model.seats)
				if u.people.alive<=0 and r.fire<a.tick: outcomes.lost+=1.
			if n==0: continue
			for k in outcomes: outcomes[k]/=float(n)
			var s:int=a.team
			var point_gain:int=b.scores[s]-a.scores[s]
			var opponent_gain:int=b.scores[1-s]-a.scores[1-s]
			outcomes.control=float(point_gain-opponent_gain)/maxi(1,point_gain+opponent_gain)
			outcomes.retask=clampi(shifts.get(a.group,0)-a.switches,0,5)
			a.outcome=outcomes
			a.count=n
			a.age=age
			a.erase("scores")
			a.erase("switches")
			rows.append(a)
		pending=keep

var collection_lease:=preload("lease.gd").new()

func run_match(mid:String,index:int,value:int,steps:int,file:FileAccess) -> bool:
	var config:=B.Maps.load_map(B.Maps.folder(mid),true,false)
	if config.map_id!=mid: return false
	var b:=B.new(value,config)
	if b.infantry.weights.is_empty(): return false
	var actor:=Trial.new(value+997)
	b.field_policy=actor
	b.weapons.recorder=actor
	b.pilot=[true,true]
	for plan in b.deployment:
		if not plan: return false
		plan.log_actions=true
	var start:=Time.get_ticks_msec()
	while b.time<steps and b.winner<0:
		if not collection_lease.active(): return false
		b.step()
		actor.observe(b)
	actor.settle(b,true)
	var purchases:=[]
	for side in 2:
		for event in b.deployment[side].events:
			if event[1]==side and event[3]==0 and event[6]>0:
				purchases.append([event[0],side,event[2],event[8],event[6]])
	var match_data:={"map":mid,"seed":value,"round":index,"time":b.time,"winner":b.winner,
		"squads":actor.total,"fire":actor.fired,"room":actor.indoors,"samples":actor.samples,
		"purchases":purchases,"unpaid":actor.unpaid,"rows":actor.rows}
	file.store_line(JSON.stringify(match_data,"",true,true))
	file.flush()
	print("FIELD ",index," ",mid," ",value," ",b.time," ",actor.samples," usable ",actor.rows.size(),
		" fire ",actor.fired,"/",actor.total," indoor ",actor.indoors," ms ",Time.get_ticks_msec()-start)
	return file.get_error()==OK

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.size()<4 or int(args[1])<1 or int(args[2])<1 or int(args[3])<1:
		quit(2)
		return
	var file:=FileAccess.open(args[0],FileAccess.WRITE)
	if not file:
		quit(1)
		return
	for i in range(int(args[1]),int(args[1])+int(args[2])):
		for j in MAPS.size():
			var value:=7811151+(i-1)*1009+37*j
			if not run_match(MAPS[j],i,value,int(args[3]),file):
				quit(1)
				return
	file.close()
	quit()
