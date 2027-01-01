extends SceneTree
const B=preload("res://sim/battle.gd")
const C=B.Catalog
const Count=preload("res://counts.gd")
const Risk=preload("res://tests/frontage_score.gd")

func _init():
	var args:=OS.get_cmdline_user_args()
	var seed_id:=int(args[1])
	var side:=seed_id%2
	var foe:=1-side
	Count.foe=foe
	var variant:=int(args[3])
	var ticks:=int(args[2])
	var supported:=variant>=3
	var denial:=variant>=4
	var mass:=variant==5
	var b:=B.new(seed_id,B.Maps.load_map(B.Maps.folder(args[0]),true,false))
	assert(b.map.extent==5000)
	b.parallel=false
	if supported: b.configure_versus(false)
	b.pilot=[false,false]
	b.pilot[side]=true
	b.tactics.enabled[foe]=false
	b.tactics.approach.enabled[foe]=false
	b.weapons.selection.enabled[foe]=false
	b.air.director.policy[foe]=PackedFloat32Array(JSON.parse_string(FileAccess.get_file_as_string("res://air_ref.json")).weights)
	b.tactics.fire_pace.enabled[foe]=false
	var dice:=RandomNumberGenerator.new()
	dice.seed=seed_id
	var lane:=dice.randi_range(0,4)
	var centers:=[b.points[lane],b.points[(lane+2)%5]]
	if mass:
		for j in [1,3,4]: centers.append(b.points[(lane+j)%5])
	var units:=[]
	var goal:=[]
	var dist:=[]
	b.income=.85
	b.support.batteries[side].available=0
	if supported: b.support.batteries[foe].available=0
	if denial: b.readiness(foe).level=1
	# The learner sees neither the opponent's private clock nor the
	# exercise schedule. Include escalation with no enemy launch (3),
	# surprise launch (4), and escalation on both sides (5).
	if variant==3 or mass: b.readiness(side).level=1
	b.money=[6000.,6000.]
	var mission=b.tactics.commanders[side]
	var planner=b.deployment[side]
	if variant==1:
		b.tactics.commanders[side]=null
		planner.formation.modes[side]=planner.formation.LEGACY
	for t in 2:
		var axis:=1 if t==0 else -1
		var groups:=20 if mass else (6 if variant>=2 else 2)
		for k in groups:
			var g=b.groups[t] if k==0 else b.create(t,"Wing",2)
			g.tempo=(seed_id+k)%3
			g.density=(seed_id+1+k)%3
			var kit:=[0,0,1,2,8,3,5,C.HIND,C.GUN] if k%2==0 else [0,1,2,3,4,5,C.SAM]
			if mass:
				kit.append_array([C.SAM] if k%2==0 else [0,2,1])
			var center:Vector2=centers[k%centers.size()]
			var offset:=float(k/centers.size()-(groups/centers.size()-1)*.5)*115.
			g.size=kit.size()
			for j in kit.size():
				var id:=B.Eras.sku(kit[j],(seed_id+j+k)%3)
				var depth:=dice.randf_range(58.,122.) if k%2==0 else dice.randf_range(135.,225.)
				if kit[j] in [C.HIND,C.SAM,4,5]: depth+=120.
				var pos:=center+Vector2(-axis*depth,offset+(j-3)*13.+dice.randf_range(-6.,6.))
				g.roster.append(id)
				var u=b.spawn(g,id,b.map.landing(pos,false,b.seq,1.1))
				if u.aerial:
					u.ammo=25 if k<2 else 12+4*k
					u.at_rounds=1
				elif j==1: u.ammo=14
				units.append(u)
				goal.append(center)
				dist.append(u.pos.distance_to(center))
			g.center=center-Vector2(axis*(100.+80.*(k%2)),-offset)
			# In support exercises the learner must choose the destination.
			# Only the scripted opposition gets a fixed attack order.
			if not supported or t!=side:
				var target:=center+Vector2(axis*12.,offset*.24)
				b.issue(g,B.ADVANCE,PackedVector2Array([target-Vector2(0,56),target+Vector2(0,56)]))
				g.plan_due=30+(k%2)*40
		for kind in [C.FIGHTER,C.STRIKER,C.INTERCEPTOR]:
			b.air.buy(b,t,kind,false,(seed_id+kind)%3)
		b.money[t]=1150.+float((seed_id/2)%4)*200.
	var returning:=[]
	if variant==2:
		var wing=b.create(side,"Reserve",1)
		wing.size=5
		var direction:=1 if side==0 else -1
		for j in 5:
			var id:=B.Eras.sku(C.HIND if j<3 else 1,(j+seed_id)%3)
			wing.roster.append(id)
			var u=b.spawn(wing,id,wing.entry+Vector2(direction*(110.+40.*j),j*15.))
			if u.aerial:
				u.ammo=20.+j*8.
				u.at_rounds=1
				returning.append(u)
		wing.center=wing.entry+Vector2(direction*160.,25.)
		b.issue(wing,B.COLUMN,PackedVector2Array([wing.center,centers[0]]))
		wing.plan_due=150
	var first_purchase:=b.seq
	var cover:=0.
	var risk:=Risk.new()
	var owned:=0.
	var scoring:=PackedInt32Array()
	var acquired:=PackedByteArray()
	acquired.resize(b.points.size())
	for i in b.points.size():
		if b.scoring_point(side,i): scoring.append(i)
		if b.owner[i]==side: acquired[i]=1
	var casualties:=0
	var artillery_ordered:=false
	var artillery_accepted:=false
	var nuclear_ordered:=false
	var nuclear_accepted:=false
	var nuclear_point:=-1
	var nuclear_reason:="unscheduled"
	var impacts:=[0,0]
	var sampled:=0
	var first:=-1
	for tick in ticks:
		if supported and tick==24:
			artillery_ordered=true
			artillery_accepted=b.support.request(b,foe,"artillery",centers[1])
		if denial and tick==maxi(45,ticks-85):
			# An earlier launch may have removed the intended flag. Use
			# the same public fallback order for both members of a pair.
			nuclear_ordered=true
			nuclear_reason="no_active_point"
			for offset in b.points.size():
				var index:=(lane+offset)%b.points.size()
				if not b.point_masks[index]: continue
				nuclear_point=index
				nuclear_accepted=b.support.request(b,foe,"nuclear",b.points[index])
				nuclear_reason=("primary" if not offset else "fallback") if nuclear_accepted else "rejected"
				break
		b.step()
		for t in 2:
			var strike=b.support.nukes[t]
			if strike.impact!=b.time: continue
			impacts[int(t==foe)]+=1
			casualties+=strike.impact_losses[side]
		if b.time%5==0:
			risk.sample(b)
			# Use the original number of paying flags. Removing a neutral
			# objective must not raise control of the remaining ones.
			sampled+=scoring.size()
			for i in scoring:
				if not b.scoring_point(side,i) or b.owner[i]!=side: continue
				if not (b.presence[i]&(foe+1)): owned+=1.
				if not acquired[i]:
					if first<0: first=b.time
					acquired[i]=1
		# Count the fraction of observed contacts covered. List order is
		# unrelated to the importance of the engagement.
		var covered:=0
		for u in b.air.clashes[side]:
			if b.air.covered(side,u.pos): covered+=1
		cover+=B.DT*covered/maxi(1,b.air.clashes[side].size())
		if b.winner>=0: break
	# All waves, including the reserve, equipment, replacement crews and
	# aircraft that were already replaced. Do not bill refill fees twice.
	var paid_loss:=[0.,0.]
	var aircraft_loss:=[0.,0.]
	var damage:=[0.,0.]
	for g in b.groups: paid_loss[g.team]+=g.lost_value
	for u in b.living:
		if u.hp>0. and not u.people.foot:
			damage[u.team]+=u.model.equipment*(1.-clampf(u.hp/u.model.hp,0.,1.))
	for f in b.air.flights:
		if f.losses and not f.aircraft.is_empty():
			aircraft_loss[f.team]+=f.losses*C.spare(f.aircraft[0].model)
	var loss:=[0.,0.]
	for t in 2: loss[t]=paid_loss[t]+aircraft_loss[t]+damage[t]
	var advance:=0.
	for i in units.size():
		var u=units[i]
		if u.team==side and u.hp>0 and not u.aerial and u.role!=5:
			advance+=clampf(dist[i]-u.pos.distance_to(goal[i]),-120.,180.)
	var s:Dictionary=b.air.stats[side]
	var air:float=cover*.32+minf(s.supremacy,75.)*.08+s.air_damage*.095+s.support*.24+s.assist*2.+minf(s.interceptions,4)*.68+s.returned*.7-s.air_shots*.24-s.strikes*.16
	var flags:int=b.scores[side]-b.scores[foe]
	var reinforcement:=0.
	for u in b.living:
		if u.team!=side or u.id<first_purchase or u.staging or u.hp<=0: continue
		var progress:float=absf(u.pos.x-b.groups[u.group].entry.x)
		reinforcement+=minf(progress/400.,1.)*u.model.price
	var score:float=reinforcement*.012+flags*.85+(loss[foe]-1.15*loss[side])*.055+advance*.022+air*.45
	var exposure:=risk.results()
	score-=42.*exposure[side].penalty
	var control:=owned/maxi(1,sampled)
	if supported:
		# Reward successful occupation. Units screening another approach
		# need not rush their original assembly point to earn progress.
		score+=48.*control-.017*advance-.5*casualties
	for u in returning:
		if u.hp>0 and u.state==0:
			score+=.045*u.ammo_level()+.005*minf(650.,u.pos.distance_to(b.groups[u.group].entry))
	var hits:=Count.hits
	hits.merge({"mission":mission.calls[side],"dispatch":planner.dispatch.calls[side],"mix":planner.mix.calls[side],"formation":planner.formation.calls[side],"squad":b.tactics.calls[0],"command":b.tactics.calls[1],"air":b.air.director.calls[side],"rotation":b.rotation.net.calls})
	hits.command-=hits.mission
	var row:={"seed":seed_id,"map":args[0],"variant":variant,"extent":b.map.extent,"ticks":b.time,"score":score,"own":loss[side],"enemy":loss[foe],"flags":flags,"reinforcement":reinforcement,"advance":advance,"air":air,"hits":hits,"units":b.seq,"native":b.map.native}
	row.risk=exposure
	row.initial=units.size()
	row.losses={"crew_and_equipment":paid_loss,"aircraft":aircraft_loss,"damage":damage}
	row.scoring=scoring.size()
	row.paid_seconds=owned
	row.control=control
	row.first=first
	row.nukes=[b.support.nukes[side].launches,b.support.nukes[foe].launches]
	row.impacts=impacts
	row.orders={"artillery":artillery_ordered,"artillery_accepted":artillery_accepted,
		"nuclear":nuclear_ordered,"nuclear_accepted":nuclear_accepted,
		"nuclear_point":nuclear_point,"reason":nuclear_reason}
	row.shells=[b.support.batteries[side].landed,b.support.batteries[foe].landed]
	row.blast_tick_loss=casualties
	row.winner=b.winner
	var file:=FileAccess.open("res://result.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(row))
	file.close()
	quit()
