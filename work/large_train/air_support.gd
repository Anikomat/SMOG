extends SceneTree
## Paired air and command-support diagnostics. Only "full" starts empty.
## No synthetic contacts, injected damage or disclosure of hidden enemies.
const B=preload("res://sim/battle.gd")
const C=B.Catalog
const Count=preload("res://counts.gd")
const Risk=preload("res://tests/frontage_score.gd")
var calls:=[[0,0,0,0],[0,0,0,0]]
var targets:=[[],[]]
var choices:=[[],[]]
var impacts:=[0,0]
var lost_wings:=[0.,0.]
var credited:=[0,0]
var control:=[0.,0.]
var initial:=[[],[]]

func prepare(b:B,scenario:String,seed_id:int) -> bool:
	b.pilot=[true,true]
	b.parallel=false
	if scenario=="full": return true
	# Short diagnostic episodes need an actual contested point before a
	# flight can be assigned. Only support episodes bypass escalation.
	var storm:=scenario=="support"
	var staggered:=scenario=="intermittent"
	var early:=seed_id/2%2
	if storm: b.escalation.level=1+seed_id%4
	var middle:=Vector2.ONE*b.map.extent*.5
	var order:=Array(b.points)
	order.sort_custom(func(a,z): return a.distance_squared_to(middle)<z.distance_squared_to(middle))
	if order.size()<5: return false
	for team in 2:
		var sign_x:=(1 if team==0 else -1)
		b.money[team]=6000.
		if storm: b.support.batteries[team].available=0
		for k in 2:
			var g:=b.groups[team] if k==0 else b.create(team,"Wing",2)
			var objective:Vector2=order[1+k+team*2] if storm else order[k]
			# Alternate between dispersed and crowded objectives; keep the
			# same initial geometry when comparing the opposing policies.
			var shared:=storm and seed_id/4%2==0 and k==1
			if shared: objective=order[1+team*2]
			var center:=objective+Vector2(sign_x*12.,0.) if storm else objective-Vector2(sign_x*175.,0.)
			if shared: center.y+=62.
			var ids:=[0,1,2,8,0,3,6,7,12,C.GUN if k==0 else C.SAM,5,C.HIND]
			if staggered and (k==1 or team==early): ids[-1]=3
			g.size=ids.size()
			for j in ids.size():
				var sku:=B.Eras.sku(ids[j],(seed_id+k+j)%3)
				var pos:=center+Vector2((j%3-1)*16.,(j/3-1.5)*19.)
				# Two scouts on the rim and an opposing patrol make some
				# legal centres trade off coverage against friendly exposure.
				if storm and k==0 and j in [5,8]: pos.x-=sign_x*168.
				g.roster.append(sku)
				b.spawn(g,sku,b.map.landing(pos,false,b.seq,1.1))
			g.center=center
			var goal:Vector2=order[0] if storm and k==1 else center if storm else objective
			b.issue(g,B.ADVANCE,PackedVector2Array([goal-Vector2(0,42),goal+Vector2(0,42)]))
			g.plan_due=90
			if storm:
				# Give each side its own observer in the exercise. Normal
				# visibility, terrain and casualty checks still apply.
				var scout:=b.create(team,"Observer",2)
				var station:Vector2=order[1+k+(1-team)*2]
				station=(station+Vector2(185.*sign_x,0.)).clampf(1.,b.map.extent-1.)
				scout.size=1
				scout.roster.append(C.HIND)
				b.spawn(scout,C.HIND,station)
				if k==0:
					scout.size+=1
					scout.roster.append(3)
					var flank:=station-Vector2(sign_x*65.,0.)
					b.spawn(scout,3,b.map.landing(flank,false,b.seq,1.1))
				scout.center=station
				scout.plan_due=90
		var kinds:=[C.FIGHTER,C.STRIKER,C.INTERCEPTOR]
		if scenario=="patrol" and early==0: kinds.insert(2,C.FIGHTER)
		if staggered:
			kinds=[C.FIGHTER,C.STRIKER] if team==early else [C.STRIKER,C.FIGHTER]
			if team!=early: b.air.next_react[team]=37+16*(seed_id%4)
		for kind in kinds:
			if b.air.buy(b,team,kind,false,(seed_id+kind)%3)<0: return false
		b.money[team]=1200.
	for u in b.living: initial[u.team].append(u)
	return true

func observe(b:B):
	for team in 2:
		for flight in b.air.crews[team]:
			if flight.kind==C.FIGHTER and flight.task>0 and flight.since==b.time:
				choices[team].append([b.time,flight.id,flight.task])
		var t:=b.support
		var a:=t.batteries[team]
		var w:=t.blizzards[team]
		var n:=t.nukes[team]
		var starts:=[a.due-a.WARNING,t.stand_until[team]-t.STAND_TIME,w.due-w.WARNING,n.due-n.WARNING]
		for i in starts.size():
			if b.time!=starts[i]: continue
			calls[team][i]+=1
			if i!=1:
				var p:Vector2=[a.target,Vector2.ZERO,w.target,n.target][i]
				targets[team].append([b.time,i,p.x,p.y])
		if n.impact==b.time: impacts[team]+=1
		var contacts:=0
		var protected_count:=0
		for u in b.air.clashes[team]:
			if u.hp<=0. or u.seen<b.time: continue
			contacts+=1
			if b.air.covered(team,u.pos): protected_count+=1
		if contacts: control[team]+=B.DT*protected_count/contacts
		# Use the replacement price of the actual type, including casualties
		# that have already been replaced when the match ends.
		if credited[team]!=b.air.stats[team].lost:
			credited[team]=b.air.stats[team].lost
			lost_wings[team]=0.
			for flight in b.air.crews[team]:
				var losses:int=C.FORMATION+flight.replaced-flight.alive()
				lost_wings[team]+=losses*C.spare(flight.aircraft[0].model)

func _init():
	var args:=OS.get_cmdline_user_args()
	var key:=args[0]
	var seed_id:=int(args[1])
	var ticks:=int(args[2])
	var scenario:=args[3]
	var cfg:=B.Maps.load_map(B.Maps.folder(key),true,false)
	if cfg.get("map_id","")!=key or cfg.has("error"):
		printerr("Invalid arena ",key)
		quit(2)
		return
	var b:=B.new(seed_id,cfg)
	var policy:Array=JSON.parse_string(FileAccess.get_file_as_string("res://air_trial.json"))
	for team in 2: b.air.director.policy[team]=PackedFloat32Array(policy[team])
	if not b.map.native or not b.air.director.available or not prepare(b,scenario,seed_id):
		printerr("Missing native simulator, checkpoint or deployment")
		quit(2)
		return
	var monitor:=Risk.new()
	for tick in ticks:
		b.step()
		observe(b)
		if b.time%5==0: monitor.sample(b)
		if b.winner>=0: break
	var risk:Array=monitor.results()
	var score:=[]
	var metrics:=[]
	var hits:=[]
	var losses:=[0.,0.]
	for team in 2:
		for u in initial[team]: losses[team]+=u.model.price*(1.-clampf(u.hp/u.model.hp,0.,1.))
	for team in 2:
		var a:Dictionary=b.air.stats[team]
		var tk:float=b.discipline.cost[team]
		var air:float=control[team]*.32+minf(a.supremacy,75.)*.08+a.air_damage*.095+a.support*.24
		# A change of task alone can award interception credit with identical
		# trajectories. Record this contribution separately.
		var bonus:=0. if scenario=="intermittent" else minf(a.interceptions,4)*.68
		air+=a.assist*2.+bonus+a.returned*.7-lost_wings[team]*.068-a.air_shots*.24-a.strikes*.16
		var flags:int=b.scores[team]-b.scores[1-team]
		var victory:=0. if b.winner<0 or b.winner>1 else (100. if b.winner==team else -100.)
		var value:float=flags*.85+air*.45+victory-tk-30.*risk[team].penalty+(losses[1-team]-losses[team])*.055
		score.append(value)
		hits.append({"air":b.air.director.calls[team],"support":Count.support_calls[team],"exposed":Count.exposed_calls[team]})
		metrics.append({"air":air,"flags":flags,"control":control[team],"stats":a,"loss_cost":lost_wings[team],"initial_loss":losses[team],
			"choices":choices[team],"interception_credit":bonus*.45,
			"friendly_cost":tk,"friendly_causes":b.discipline.causes[team],"skills":calls[team],"targets":targets[team],"impacts":impacts[team]})
	var row:={"seed":seed_id,"map":key,"variant":scenario,"ticks":b.time,"winner":b.winner,"native":b.map.native,
		"score":score,"metrics":metrics,"hits":hits,"risk":risk,"risk_active":true,
		"defcon":b.escalation.level,"dust":1.-b.map.atomic_visibility,"active_points":b.point_masks.size()-b.point_masks.count(0)}
	var file:=FileAccess.open("res://result.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(row))
	file.close()
	quit()
