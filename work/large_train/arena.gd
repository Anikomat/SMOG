extends SceneTree
const B=preload("res://sim/battle.gd")
const C=B.Catalog
const Count=preload("res://counts.gd")

func _init():
	var args:=OS.get_cmdline_user_args()
	var seed_id:=int(args[1])
	var side:=seed_id%2
	var foe:=1-side
	var b:=B.new(seed_id,B.Maps.load_map(B.Maps.folder(args[0]),true,false))
	assert(b.map.extent==5000)
	b.parallel=false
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
	var units:=[]
	var goal:=[]
	var dist:=[]
	b.income=.85
	b.support.batteries[side].available=0
	b.money=[6000.,6000.]
	var mission=b.tactics.commanders[side]
	var planner=b.deployment[side]
	var variant:=int(args[3])
	if variant==1:
		b.tactics.commanders[side]=null
		planner.formation.modes[side]=planner.formation.LEGACY
	for t in 2:
		var axis:=1 if t==0 else -1
		for k in (6 if variant==2 else 2):
			var g=b.groups[t] if k==0 else b.create(t,"Wing",2)
			g.tempo=(seed_id+k)%3
			g.density=(seed_id+1+k)%3
			var kit:=[0,0,1,2,8,3,5,C.HIND,C.GUN] if k%2==0 else [0,1,2,3,4,5,C.SAM]
			var center:Vector2=centers[k%2]
			var offset:=float((k/2)-1)*115. if variant==2 else 0.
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
			var target:=center+Vector2(axis*12.,offset*.24)
			b.issue(g,B.ADVANCE,PackedVector2Array([target-Vector2(0,56),target+Vector2(0,56)]))
			g.plan_due=30+(k%2)*40
		for kind in [C.FIGHTER,C.STRIKER,C.INTERCEPTOR]:
			b.air.buy(b,t,kind,false,(seed_id+kind)%3)
		b.money[t]=1150.+float(seed_id%4)*200.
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
	for tick in int(args[2]):
		b.step()
		if tick%20==0: b.air.director.decide(b,b.air,foe,false)
		for u in b.air.clashes[side]:
			if b.air.covered(side,u.pos): cover+=B.DT
			break
	var loss:=[0.,0.]
	var advance:=0.
	for i in units.size():
		var u=units[i]
		loss[u.team]+=u.model.price*(1.-clampf(u.hp/u.model.hp,0.,1.))
		if u.team==side and u.hp>0 and not u.aerial and u.role!=5:
			advance+=clampf(dist[i]-u.pos.distance_to(goal[i]),-120.,180.)
	for f in b.air.flights:
		for p in f.aircraft:
			if p.state==B.Airspace.Jet.LOST: loss[f.team]+=p.model.price*.5
	var s:Dictionary=b.air.stats[side]
	var air:float=cover*.32+minf(s.supremacy,75.)*.08+s.air_damage*.095+s.support*.24+s.assist*2.+minf(s.interceptions,4)*.68+s.returned*.7-s.air_shots*.24-s.strikes*.16
	var flags:int=b.scores[side]-b.scores[foe]
	var reinforcement:=0.
	for u in b.living:
		if u.team!=side or u.id<first_purchase or u.staging or u.hp<=0: continue
		var progress:float=absf(u.pos.x-b.groups[u.group].entry.x)
		reinforcement+=minf(progress/400.,1.)*u.model.price
	var score:float=reinforcement*.012+flags*.85+(loss[foe]-1.15*loss[side])*.055+advance*.022+air*.45
	for u in returning:
		if u.hp>0 and u.state==0:
			score+=.045*u.ammo_level()+.005*minf(650.,u.pos.distance_to(b.groups[u.group].entry))
	var hits:=Count.hits
	hits.merge({"mission":mission.calls[side],"dispatch":planner.dispatch.calls[side],"mix":planner.mix.calls[side],"formation":planner.formation.calls[side],"squad":b.tactics.calls[0],"command":b.tactics.calls[1],"air":b.air.director.calls[side],"rotation":b.rotation.net.calls})
	if variant==2: hits.command-=hits.mission
	var row:={"seed":seed_id,"map":args[0],"variant":variant,"extent":b.map.extent,"ticks":b.time,"score":score,"own":loss[side],"enemy":loss[foe],"flags":flags,"reinforcement":reinforcement,"advance":advance,"air":air,"hits":hits,"units":b.seq,"native":b.map.native}
	var file:=FileAccess.open("res://result.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(row))
	file.close()
	quit()
