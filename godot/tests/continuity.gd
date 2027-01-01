extends SceneTree
## A normal, unmodified match with both sides on autopilot. Test that
## every original roster slot and every dollar can be accounted for.
const Session=preload("res://sim/session.gd")
const B=Session.Battle
const F=B.Deployment.Formation
var error:=""
var checks:=0
var labels:={}
var waves:=[{},{}]
var first_shot:=-1
var high_water:=0
var trace:FileAccess
var samples:=PackedFloat32Array()
var accounting:=[0.,0.]
var seen_again:={}
var original:={}
var emptied:={}
var restored:={}

func check(value:bool,message:String):
	checks+=1
	if not value and error.is_empty():
		error=message
		printerr("CONTINUITY ",message)

func inspect(b:B):
	var paid:=[0.,0.]
	var initial:=[0,0]
	var total:=0
	for g in b.groups:
		if not g.size: continue
		var key:="%d @ %d"%[g.id,b.time]
		total+=g.units.size()
		if not labels.has(g.id): labels[g.id]=g.label
		check(g.alive and g.label==labels[g.id],"group identity "+key)
		check(g.roster.size()==g.size and g.size==g.arrivals.size()+g.units.size()+g.parked.size()+g.vacancies.size(),"headcount "+key)
		var lift:=F.capacity(b.data,g.roster)
		check(lift.x>0 and lift.x<=lift.y,"nominal lift "+key)
		var roster:=g.roster.duplicate()
		var value:=b.cost(roster)
		initial[g.team]+=value
		paid[g.team]+=value+g.spent
		var staged:=0
		var occupied:={}
		var frontage:={}
		# A paid truck parked at the gate keeps its slot off the battlefield.
		for truck in g.parked:
			check(truck.role==5 and not b.living.has(truck) and not g.units.has(truck),"depot only "+key)
		for u in g.units+g.parked:
			if u.staging: staged+=1
			check(u.slot>=0 and u.slot<g.size and g.roster[u.slot]==u.model.sku and not frontage.has(u.slot),"unique frontage "+key)
			frontage[u.slot]=true
			check(u.group==g.id and u.team==g.team and not occupied.has(u.roster_slot),"unique slot "+key)
			check(u.roster_slot>=0 and u.roster_slot<g.size and g.roster[u.roster_slot]==u.model.sku,"model restored to valid slot "+key)
			if u.roster_slot<0 or u.roster_slot>=g.size: return
			occupied[u.roster_slot]=true
			roster[u.roster_slot]=-1
			var slot:=Vector2i(g.id,u.roster_slot)
			if not original.has(slot): original[slot]=u.id
			elif original[slot]!=u.id: seen_again[slot]=true
		check(g.staged==staged,"staging count "+key)
		if g.units.is_empty() and g.parked.is_empty() and not g.losses.is_empty(): emptied[g.id]=true
		if emptied.has(g.id) and not g.units.is_empty(): restored[g.id]=true
		if g.last_wave==b.time:
			var w:Dictionary=waves[g.team]
			w[g.wave_size]=int(w.get(g.wave_size,0))+1
		for ticket in g.arrivals+g.vacancies:
			var slot:int=ticket.index
			check(slot>=0 and slot<g.size and g.roster[slot]==ticket.sku and not occupied.has(slot),"unique pending slot "+key)
			occupied[slot]=true
		roster=roster.filter(func(id):return id>=0)
		var outstanding:=g.queue+g.losses
		roster.sort()
		outstanding.sort()
		check(roster==outstanding,"unfilled and missing match roster "+key)
	check(total==b.living.size(),"orphan squads")
	for team in 2:
		var planes:=0
		var replaced:=0
		var fees:=0
		var stats:Dictionary=b.air.stats[team]
		for f in b.air.crews[team]:
			planes+=f.alive()
			replaced+=f.replaced
			fees+=f.aircraft[0].model.price+f.refill_cost
		check(planes+stats.lost==stats.bought*B.Catalog.FORMATION+replaced,"aircraft count")
		check(fees==stats.spent and replaced==stats.refits,"airframe payments")
		check(initial[team]==b.land_paid[team],"all initial ground orders charged exactly once")
		var gap:float=accounting[team]-b.money[team]-fees-paid[team]
		check(absf(gap)<.001 and b.money[team]>=-.00001,"ledger mismatch %d %.5f"%[team,gap])

func observe(frame:Dictionary):
	var units:=[]
	for g in frame.groups:
		if g.team: continue
		var links:=0
		for i in range(g.first,g.end):
			if frame.tracks.has(i): links+=1
		units.append({"id":g.id,"name":g.label,"x":roundi(g.center.x),"y":roundi(g.center.y),"front":g.front,
			"full":g.size,"ready":g.ready,"engaged":g.engaged,"cover":g.evading,"mounted":g.mounted,"staged":g.staged,
			"links":links,"loss":g.losses,"queued":g.queued,"mode":g.mode})
	trace.store_line(JSON.stringify({"t":frame.tick,"groups":units,"score":frame.scores,"shots":frame.shots.size(),
		"tracks":frame.tracks.size(),"passengers":frame.passengers.size(),"cover":frame.hiding.size(),"aircraft":frame.air.crews.size(),"sorties":frame.air.stats.launched,
		"rockets":frame.air.stats.strikes,"on_flak":frame.air.stats.flak_strikes,"air_targets":frame.air.planes.filter(func(p):return p.has("strike"))}))

func _init():
	var args:=OS.get_cmdline_user_args()
	var id:=args[0] if args.size() else "freight"
	var limit:=int(args[1]) if args.size()>1 else 1050
	var data:=B.Maps.load_map(B.Maps.folder(id),true,false)
	var session:=Session.new(data)
	var b:=session._battle
	b.pilot=[true,true]
	if "--trace" in args:
		var path:=ProjectSettings.globalize_path("res://../work/ingame/local/")
		DirAccess.make_dir_recursive_absolute(path)
		trace=FileAccess.open(path+id+"-live.jsonl",FileAccess.WRITE)
	for team in 2: accounting[team]=b.money[team]
	while b.time<limit and b.winner==-1 and error.is_empty():
		var start:=Time.get_ticks_usec()
		for team in 2: accounting[team]+=(180.+1080.*b.heat)*b.income/300.
		b.step()
		var frame:=session._snapshot(true)
		samples.append((Time.get_ticks_usec()-start)/1000.)
		if b.weapons.fired and first_shot<0: first_shot=b.time
		high_water=maxi(high_water,b.living.size())
		if b.time%5==0 or b.time==limit:
			inspect(b)
			if trace: observe(frame)
	if trace: trace.close()
	if id=="freight" and limit>=1050:
		check(first_shot>0 and first_shot<limit,"contact")
		check(seen_again.size()>0,"paid replacement took its original slot")
		for s in 2:
			check(b.transport.pickups[s]>0 and b.transport.drops[s]>0,"actual lift")
			check(b.replacements_paid[s]>0,"combat losses replaced")
			check(not waves[s].is_empty(),"mustered in batches")
	samples.sort()
	print("LIVE ",id," ticks ",b.time," result ",b.scores," winner ",b.winner," contact ",first_shot," shots ",b.weapons.fired," peak ",high_water," ms median %.2f p95 %.2f"%[samples[samples.size()/2],samples[floori(samples.size()*.95)]])
	print("WAVES ",waves," new occupants ",seen_again.size()," groups refilled from zero ",restored.size()," / ",emptied.size()," money ",b.money," rebuilt ",b.replacements_paid)
	print("FIELD pick up ",b.transport.pickups," drop ",b.transport.drops," shelter ",b.defilade.kinds," felled ",b.environment.felled," manpads ",[b.air.stats[0].manpads,b.air.stats[1].manpads]," air refits ",[b.air.stats[0].refits,b.air.stats[1].refits])
	print("AIR OPS ",JSON.stringify(b.air.stats))
	print("CONTINUITY checks ",checks," failures ",int(not error.is_empty()))
	quit(int(not error.is_empty()))
