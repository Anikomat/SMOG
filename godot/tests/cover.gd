extends SceneTree
const Battle=preload("res://sim/battle.gd")
const D=Battle.Defilade
const Arenas=preload("res://tests/arenas.gd")
var checks:=0
var fails:=0

func expect(value:bool,what:String):
	checks+=1
	if not value:
		printerr("COVER failed ",what)
		fails+=1

func arena(objects:=[],ridge:=false):
	var a:=Arenas.arena(4,0)
	a.grid.fill(0)
	if ridge:
		for j in range(48): a.elevation[j*48+11]=3
	a.environment={"objects":objects,"weather":"clear"}
	var b:=Battle.new(4,a)
	b.time=5
	b.pilot=[false,false]
	b.groups[0].size=1
	b.groups[1].size=1
	b.air.auto_enabled=false
	b.income=0.
	return b

func pair(b,id:int):
	var u=b.spawn(b.groups[0],id,Vector2(100,100))
	var v=b.spawn(b.groups[1],2,Vector2(170,100))
	v.seen=20
	v.cooldown.fill(100)
	v.gun_yaw=PI
	v.heading=PI
	b.issue(b.groups[0],b.ADVANCE,PackedVector2Array([Vector2(240,60),Vector2(240,140)]))
	return [u,v]

func personal():
	var b=arena()
	var a=pair(b,0)
	var u=a[0]
	var v=a[1]
	var dest=u.goals.duplicate()
	u.at_rounds=0
	v.seen=-1
	b.weapons.resolve(b)
	expect(not u.concealment,"no invisible tank")
	v.seen=b.time+1
	b.time=10
	v.seen=12
	b.weapons.resolve(b)
	expect(u.concealment==D.DOWN and u.prone,"stand down in the open without RPG")
	var w=v.model.weapons[0]
	var low=b.weapons.hit_chance(b.map,u,w,v.pos,u.pos,70.,1.)
	u.prone=false
	expect(low<b.weapons.hit_chance(b.map,u,w,v.pos,u.pos,70.,1.),"lower profile affects accuracy")
	b.time=20
	v.seen=-1
	b.weapons.resolve(b)
	expect(not u.concealment and u.goals==dest,"lost contact resumes same slot")
	u.at_rounds=2
	v.seen=60
	v.pos=Vector2(129,100)
	b.time=25
	b.weapons.resolve(b)
	expect(not u.concealment,"functional launcher answers armour")
	for j in u.people.health.size():
		for s in u.model.kits[j]:
			if u.model.weapons[int(s)].anti_tank: u.people.health[j]=0
	b.time=30
	b.weapons.resolve(b)
	expect(u.concealment!=0,"dead launcher operator no longer protects squad")
	b.issue(b.groups[0],b.MOVE,PackedVector2Array([Vector2(20,110)]))
	expect(not u.concealment and not u.prone and u.avoid_until<b.time,"player order clears hide")
	b.groups[0].tempo=b.Group.Tempo.PRESSURE
	b.issue(b.groups[0],b.ADVANCE,dest)
	b.time=40
	b.weapons.resolve(b)
	expect(u.avoid_until<=b.time+5 and u.cover_probe>u.avoid_until,"pressure breaks contact briefly")

func objects():
	var b=arena()
	var a=pair(b,0)
	var u=a[0]
	u.at_rounds=0
	var v=a[1]
	var ally=b.spawn(b.groups[0],2,Vector2(105,106))
	b.weapons.resolve(b)
	expect(u.concealment==D.HULL and u.avoid.x<ally.pos.x,"use live friendly armour")
	var p:Vector2=u.avoid
	var block=b.traffic.intercept(b,v,u,-1,v.pos,p,2.4,2.1,false)
	expect(block.y>=0 and b.traffic.owners[int(block.y)]==ally,"actual ray intercepted")
	ally.hp=0
	b.time+=10
	v.seen=b.time
	b.weapons.resolve(b)
	expect(u.concealment==D.DOWN,"lost hull invalidates shelter")
	for id in [1,2,3,5]:
		b=arena()
		a=pair(b,id)
		a[0].at_rounds=0
		a[0].ammo=0
		b.spawn(b.groups[0],2,Vector2(105,106))
		b.weapons.resolve(b)
		expect(a[0].concealment==D.DOWN,"vehicles never seek a friendly hull %d"%id)
	b=arena([{"kind":"house","at":[94,109],"size":[7,7,6]}])
	a=pair(b,6)
	u=a[0]
	b.weapons.resolve(b)
	expect(u.concealment==D.HOUSE and u.house_goal==0 and b.quarters.claims.has(0),"enter a vacant house")
	b.environment.damage(0,999,false)
	b.quarters.flush(b)
	expect(u.house_goal<0 and not b.quarters.claims.has(0),"destruction cancels reservation")
	b=arena([{"kind":"house","at":[109,111],"size":[8,12,7]}])
	a=pair(b,5)
	b.weapons.resolve(b)
	expect(a[0].concealment==D.WALL and not b.map.clear(a[1].pos,a[0].avoid,true),"drive out of the building's fire lane")
	b=arena()
	a=pair(b,3)
	for p2 in [Vector2(92,100),Vector2(84,100)]: b.map.tiles[b.map.index(p2)]=2
	b.weapons.resolve(b)
	expect(a[0].concealment==D.WOODS and b.map.sheltered(a[0].avoid),"scout car falls back to woodline")
	b=arena([],true)
	a=pair(b,5)
	b.weapons.resolve(b)
	expect(a[0].concealment==D.FOLD and a[0].avoid.x<92,"reverse slope breaks line of sight")
	for role in [0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,19,20]:
		b=arena()
		a=pair(b,role)
		a[0].at_rounds=0
		a[0].ammo=0
		b.weapons.resolve(b)
		expect(a[0].concealment==D.DOWN,"no ammunition fallback %d"%role)

func reach():
	var b=arena()
	var truck=b.spawn(b.groups[0],5,Vector2(12,93))
	var launcher=b.spawn(b.groups[1],1,Vector2(366,93))
	launcher.cooldown.fill(100.)
	launcher.seen=b.time
	b.weapons.resolve(b)
	expect(launcher.model.directRange>=354. and truck.covered_from==launcher.id,"long range direct-fire missile beyond 320")
	b=arena()
	var heli=b.spawn(b.groups[0],b.Catalog.HIND,Vector2(92,120))
	heli.ammo=0
	heli.at_rounds=0
	var infantry=b.spawn(b.groups[1],0,Vector2(232,120))
	infantry.seen=b.time
	infantry.man_rounds=0
	b.weapons.resolve(b)
	expect(heli.covered_from==infantry.id and heli.concealment==D.BREAK,"helicopter respects possible shoulder missile without reading ammunition")
	var altitude:float=heli.altitude
	b.move(heli,b.groups[0])
	expect(heli.altitude<altitude,"break lowers flight profile")
	b=arena()
	var light=b.spawn(b.groups[0],3,Vector2(100,120))
	var shield=b.spawn(b.groups[0],2,Vector2(105,120))
	var red=b.spawn(b.groups[1],2,Vector2(176,120))
	red.seen=b.time
	red.cooldown.fill(100.)
	shield.cooldown.fill(100.)
	b.weapons.resolve(b)
	var ammo:float=light.ammo
	light.gun_yaw=0.
	expect(not b.weapons.shoot(b,light,red,0) and light.ammo==ammo and shield.hp==shield.model.hp,"no direct shot through friendly hull")
	shield.hp=0.
	expect(b.weapons.Geometry.can_reach(b,light,red,light.model.weapons[0],light.pos,red.pos),"destroyed screen no longer blocks ray")

func trees():
	var b=arena([{"kind":"tree","at":[105,100]},{"kind":"tree","at":[110,100],"breakable":false},{"kind":"tree","at":[108,104]}])
	var env=b.environment
	var p=env.props
	var s=b.spawn(b.groups[0],0,Vector2(115,100))
	s.prev=Vector2(95,100)
	s.moving=true
	env.cross_trees(s)
	expect(p.stage[0]==0,"infantry cannot fell")
	var t=b.spawn(b.groups[0],2,Vector2(115,100))
	t.prev=Vector2(95,100)
	t.moving=true
	env.time=15
	var old=b.map.cover_at(p.cells[0])
	env.cross_trees(t)
	env.cross_trees(t)
	env.flush(b)
	expect(p.stage[0]==3 and p.stage[1]==0 and p.stage[2]==0 and env.felled==1,"swept hull only hits unfixed trunk once")
	expect(t.brush_until>15 and b.map.cover_at(p.cells[0])<old and env.fires.is_empty(),"reduced cover and speed, no fire")
	expect(env.snapshot().stages[0]==3 and p.changed_at[0]==15,"visible damage stage")
	b=arena([{"kind":"tree","at":[110,100]}])
	t=b.spawn(b.groups[0],8,Vector2(100,100))
	b.issue(b.groups[0],b.MOVE,PackedVector2Array([Vector2(140,100)]))
	for i in 45: b.step()
	expect(b.environment.felled==1 and t.pos.x>111.,"wheeled vehicle breaks through in live step")

# Compare each catalogued ground matchup against the exact evaluation.
# Include a depleted slot, short-range exclusions, different armour facings,
# lost reactive panels and distances beyond nominal weapon range.
func equipment_checks():
	var b=arena()
	var defenders:=[]
	var n:int=b.data.units.size()
	for i in n:
		var v=b.spawn(b.groups[1],i,Vector2(130,170))
		if not v.aerial: defenders.append(v)
	var tested:=[0,0,0,0]
	for i in n:
		var u=b.spawn(b.groups[0],i,Vector2(100,170))
		for supplies in range(4):
			u.ammo=100. if supplies&1 else 0.
			u.at_rounds=1 if supplies&2 else 0
			var loaded=b.defilade.ready(u,n)
			for v in defenders:
				var known:=D.classify(loaded.guns,v.model)
				tested[known]+=1
				if known==D.Answer.CHECK: continue
				for angle in [0.,PI*.5,PI]:
					v.heading=angle
					for distance in [2.,21.,50.,212.,455.]:
						v.pos=u.pos+Vector2.RIGHT*distance
						for panels in [0,v.model.reactive]:
							v.panels=panels
							var exact:=D.can_answer(u,v,distance,loaded.guns)
							expect(exact==(known==D.Answer.ALWAYS),"conservative reply for %d/%d"%[i,v.model.sku])
							if fails: return
	expect(tested[0]==0 and tested[1]>0 and tested[2]>0 and tested[3]>0,"all reply paths exercised")

func _init():
	equipment_checks()
	personal()
	objects()
	reach()
	trees()
	print("COVER checks ",checks," failures ",fails)
	quit(int(fails>0))
