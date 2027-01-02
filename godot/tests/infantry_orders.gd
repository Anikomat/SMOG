extends "res://tests/assault.gd"
## Actual AI missions, including disappearing contacts, a spare formation,
## a real vacancy and a mounted squad arriving alongside a house.
const Board=preload("res://sim/objective_plan.gd")

func activate(b:B):
	b.money.fill(0.)
	b.pilot=[true,false]
	b.Reinforcements.track_body(b.groups[0],b.time)
	b.strategy(0)
	var g:=b.groups[0]
	check(g.mode==b.ADVANCE and g.plan_order==g.order_id and g.objective==0,"the AI issued a real advance")

func march(b:B) -> B.Squad:
	var u:=add(b,0,0,P)
	for j in 3: add(b,0,1,P+Vector2(0,12+j*8))
	activate(b)
	return u

func other(b:B):
	var second:=b.create(0,"second",0)
	for j in 4:
		second.roster.append(2)
		second.size+=1
		b.spawn(second,2,P+Vector2(60,j*7))
	second.center=P+Vector2(60,0)
	b.Reinforcements.track_body(second,b.time)
	b.issue(second,b.ADVANCE,PackedVector2Array([END-Vector2(0,34),END+Vector2(0,34)]))
	second.plan_order=second.order_id
	second.objective=0
	second.plan_type=0
	second.plan_due=b.time+600
	return second

func flicker():
	var b:=field()
	var g:=b.groups[0]
	var u:=march(b)
	var serial:=g.order_id
	var route:=u.goals.duplicate()
	var history:=g.history.size()
	other(b)
	var v:=add(b,1,0,END)
	for t in range(20,261,20):
		b.time=t
		v.seen=t if t%40==0 else t-1
		var board:=Board.new(b,0,0,Board.defaults)
		check(board.covered(g,0)==(t%40!=0),"the apparent need for the second formation changes")
		b.tactics.command(b,g,{},board.pressure,board)
		check(serial==g.order_id and u.goals==route and history==g.history.size(),"a brief contact change preserves the approach")
	b.readiness(1).level=1
	check(b.support.request(b,1,"nuclear",END),"public warning accepted")
	b.time+=1
	b.strategy(0)
	check(g.order_id!=serial and g.plan_screen.is_finite(),"the same approach can be interrupted by a public warning")
	var target:=Vector2(90,165)
	Cmd.apply(b,Cmd.order([0],b.MOVE,PackedVector2Array([target])))
	check(g.mode==b.MOVE and g.line[-1]==target and not g.plan_screen.is_finite(),"a player can take over immediately")

func vacancy():
	var b:=field()
	var g:=b.groups[0]
	other(b)
	add(b,0,0,P)
	for j in 3: add(b,0,1,P+Vector2(0,12+j*8))
	activate(b)
	check(g.plan_screen.is_finite(),"reserve first assigned to a separate approach")
	var serial:=g.order_id
	var second:=b.groups[2]
	second.retreat=true
	b.time+=20
	b.strategy(0)
	check(g.order_id!=serial and not g.plan_screen.is_finite(),"a real vacancy gets help at the next review")

const HOME:=Vector2(450,400)
const DOOR:=Vector2(432,400)
func settlement() -> B:
	var b:=field(0,[{"kind":"house","at":[450,400],"size":[14,12,8]}])
	b.time=30
	add(b,0,0,DOOR)
	add(b,0,1,DOOR-Vector2(1,0))
	add(b,0,0,P-Vector2(60,0))
	activate(b)
	return b

func arriving():
	for organic in [false,true]:
		var b:=settlement()
		var g:=b.groups[0]
		var u:=g.units[0]
		var car:=g.units[1]
		var order:=g.order_id
		var goal:=u.goals.duplicate()
		if organic:
			g.car_lift=true
			u.car.mode=u.car.MOUNTED
		else: mount(b,u,car)
		b.quarters.overwatch(b,g)
		check(u.house_goal==0 and u.house_cover_until>=0 and not u.ride and not car.rider and not u.riding_car(),"a passing squad dismounts for a window onto the flag")
		check(order==g.order_id and goal==u.goals and g.units[2].house_goal<0,"other squads keep the assigned approach")
		check(not b.quarters.unclaimed(0),"the local claim is exclusive")
		Cmd.apply(b,Cmd.order([0],b.MOVE,PackedVector2Array([P])))
		b.quarters.prepare(b,g,u)
		check(u.house_goal<0 and b.quarters.unclaimed(0),"a manual redirect releases the door")

class Fire:
	var shots:=0
	var hits:=0
	func shot(_b,u,_v,_slot,seat,_retained,_chance,hit):
		if u.team==0 and u.garrison>=0 and seat>=0:
			shots+=1
			if hit: hits+=1

func watch():
	var b:=settlement()
	var g:=b.groups[0]
	var u:=g.units[0]
	var order:=g.order_id
	var goal:=u.goals.duplicate()
	var seen:=Fire.new()
	b.weapons.recorder=seen
	for tick in 180:
		b.step()
		if u.garrison>=0: break
	check(u.garrison==0 and g.order_id==order,"an empty but useful observation post is occupied before contact")
	if u.garrison<0: return
	var t:=b.time
	add(b,1,0,HOME+Vector2(105,0))
	for tick in 180:
		b.step()
		if u.garrison<0: break
	check(seen.shots>0 and seen.hits>0,"the squad fired and hit from the room using normal spotting and weapons")
	check(u.garrison<0 and b.time-t<=125 and u.goals==goal and u.leg==0 and g.order_id==order,"the watch ends within the original advance")
	b.time+=30
	b.quarters.overwatch(b,g)
	check(u.house_goal<0,"the same watch is not repeated on the same advance")

func limits():
	for reason in ["human","release","rush","retreat","ruin","claimed","fire"]:
		var b:=settlement()
		var g:=b.groups[0]
		var u:=g.units[0]
		match reason:
			"human": Cmd.control(b,0,false)
			"release": g.release_until=b.time+5
			"rush": g.tempo=B.Group.Tempo.PRESSURE
			"retreat": b.withdraw(g,g.entry)
			"ruin": b.environment.props.stage[0]=3
			"claimed":
				var v:=add(b,1,0,HOME+Vector2(9,0))
				b.quarters.claim(b,b.groups[1],v,0,v.pos,false)
			"fire": b.environment.fires[0]=true
		b.quarters.overwatch(b,g)
		check(u.house_goal<0,"no automatic diversion under "+reason)
	var hidden:=field(0,[{"kind":"house","at":[256,400],"size":[14,12,8]}])
	hidden.time=30
	var walker:=march(hidden)
	var target:=add(hidden,1,0,P+Vector2(158,0))
	hidden.quarters.overwatch(hidden,hidden.groups[0])
	check(walker.house_goal<0,"a hidden unit away from the flag cannot attract a squad")
	spot(hidden,target)
	A.plan(hidden,hidden.groups[0])
	hidden.quarters.overwatch(hidden,hidden.groups[0])
	check(walker.house_goal==0,"the same reported target has an actual firing window")

func pursuit():
	var b:=field()
	var g:=b.groups[0]
	b.time=50
	add(b,0,0,P)
	var v:=add(b,1,1,END)
	var close:=add(b,1,0,P+Vector2(0,90))
	b.disable_point(0)
	spot(b,v)
	B.Deathmatch.hunt(b,0)
	var serial:=g.order_id
	var advance_line:=g.line.duplicate()
	check(b.deathmatch and g.mode==b.ADVANCE and serial>0,"pursuit begins with a confirmed contact")
	b.time+=60
	v.pos+=Vector2(0,120)
	spot(b,v)
	B.Deathmatch.hunt(b,0)
	check(g.order_id==serial and g.line==advance_line,"a distant change of bearing and a hidden threat do not interrupt pursuit")
	spot(b,close)
	B.Deathmatch.hunt(b,0)
	check(g.order_id==serial+1 and g.line[0].lerp(g.line[1],.5).is_equal_approx(close.pos),"a confirmed threat close to the group takes priority")
	b.time+=510
	spot(b,v)
	B.Deathmatch.hunt(b,0)
	check(g.order_id==serial+2 and g.line[0].lerp(g.line[1],.5).is_equal_approx(v.pos),"an expired pursuit can change direction")

func departures():
	for reason in ["ready","human","disabled","waiting","nearby","not_collected"]:
		var b:=field()
		var g:=b.groups[0]
		b.time=50
		var u:=add(b,0,0,P)
		var car:=add(b,0,1,P-Vector2(10 if reason=="nearby" else 42,0))
		advance(b)
		g.car_lift=reason!="disabled"
		b.pilot[0]=reason!="human"
		g.plan_order=g.order_id
		u.car.pos=u.pos
		u.people.pos.fill(u.pos)
		if reason=="waiting": u.car.ready=b.time+80
		if reason=="not_collected": u.people.pos[0]+=Vector2(15,0)
		b.transport.plan(b,g)
		if reason=="ready":
			check(not u.ride and not car.rider,"a collected motorized squad does not wait for a distant pickup")
		else:
			check(u.ride and car.rider and u.boarding,"normal pickup remains available under "+reason)
	var start:=Vector2(0,400)
	var exposed:=field()
	var sheltered:=field(0,[{"kind":"house","at":[66,415],"size":[14,12,8]}])
	var open_lane:=B.Deployment.departure(exposed,0,start,[])
	add(exposed,1,0,Vector2(125,400))
	check(open_lane==B.Deployment.departure(exposed,0,start,[]),"hidden opposition does not change the lane score")
	check(B.Deployment.departure(sheltered,0,start,[])[1]>open_lane[1],"a usable building improves the departure lane")
	sheltered.environment.props.stage[0]=3
	check(B.Deployment.departure(sheltered,0,start,[])[1]==open_lane[1],"a ruined building cannot attract new purchases")
	check(B.Deployment.departure(exposed,0,start,[Vector2(125,400)])[5]>open_lane[5],"a reported threat on a clear lane weighs against it")

func reserve_window():
	var b:=field(0,[{"kind":"house","at":[450,400],"size":[14,12,8]}])
	b.time=50
	var g:=b.groups[0]
	var u:=add(b,0,0,P)
	var v:=add(b,1,0,Vector2(533,400))
	B.Reinforcements.track_body(g,b.time)
	var board:=Board.new(b,0,0,Board.defaults)
	check(not board.contact_screen(b,g,0).is_finite(),"an unseen target cannot steer a reserve")
	spot(b,v)
	var gate:=B.Garrison.door(b,u,0)
	var mark:=board.contact_screen(b,g,0)
	check(gate.is_finite() and mark==gate and not b.sectors.contains(0,mark-END),"a reserve approaches a firing window outside the flag")
	var unknown:=add(b,1,0,HOME)
	b.quarters.claim(b,b.groups[1],unknown,0,HOME,false)
	check(board.contact_screen(b,g,0)==mark,"a hidden claim cannot change the reserve approach")
	b.environment.props.stage[0]=3
	var fallback:=board.contact_screen(b,g,0)
	check(fallback.is_finite() and fallback!=gate,"a ruined building falls back to the original approach")
	b.environment.props.stage[0]=0
	u.at_rounds=0
	u.ammo=0.
	check(board.contact_screen(b,g,0)==fallback,"a squad without ammunition cannot select a firing window")

func watch_limits():
	for reason in ["empty","warning","disabled","leg","withdrawal","fire_order"]:
		var b:=settlement()
		var g:=b.groups[0]
		var u:=g.units[0]
		match reason:
			"empty":
				u.at_rounds=0
				u.ammo=0.
			"warning":
				b.readiness(1).level=1
				check(b.support.request(b,1,"nuclear",END-Vector2(36,0)),"a warning covers the building")
			"disabled": b.tactics.enabled[0]=false
			"leg": u.goals.append(END)
			"withdrawal": g.cut=true
			"fire_order":
				var v:=add(b,1,0,Vector2(523,400))
				spot(b,v)
				A.commit(b,g,u,v,Action.FIRE,30,0)
		b.quarters.overwatch(b,g)
		check(u.house_goal<0,"preserve the active task under "+reason)
	var b:=settlement()
	var g:=b.groups[0]
	var u:=g.units[0]
	b.readiness(1).level=1
	check(b.support.request(b,1,"nuclear",END),"a public warning beyond the building")
	b.quarters.overwatch(b,g)
	check(u.house_goal==0,"a distant warning does not stop all use of buildings")
	b.environment.fires[0]=true
	b.quarters.prepare(b,g,u)
	check(u.house_goal<0 and b.quarters.unclaimed(0),"an unsafe door is released before entry")
	var exposed:=settlement()
	var guard:=exposed.groups[0].units[0]
	exposed.quarters.overwatch(exposed,exposed.groups[0])
	exposed.quarters.enter(exposed,guard)
	exposed.readiness(1).level=1
	check(exposed.support.request(exposed,1,"nuclear",END-Vector2(36,0)),"public warning arrives after entry")
	exposed.quarters.prepare(exposed,exposed.groups[0],guard)
	check(guard.garrison<0 and exposed.quarters.unclaimed(0),"an affected post is released immediately")
	exposed.quarters.prepare(exposed,exposed.groups[0],guard)
	check(guard.house_goal<0,"the standard cover search cannot reclaim the threatened post")

func roster_changes():
	for reason in ["door","inside","fire","approach","cover","bend"]:
		var b:=settlement()
		var g:=b.groups[0]
		var u:=g.units[0]
		var serial:=g.order_id
		b.money[0]=3000.
		if reason in ["door","inside"]:
			b.quarters.overwatch(b,g)
			if reason=="inside": b.quarters.enter(b,u)
		elif reason=="cover":
			u.prone=true
			u.avoid_until=b.time+20
		elif reason=="bend":
			u.goals.insert(0,u.pos)
			u.leg=1
		else:
			var v:=add(b,1,0,u.pos+Vector2(94,0))
			spot(b,v)
			A.commit(b,g,u,v,Action.FIRE if reason=="fire" else Action.CLOSE,25,0)
		var action:=u.engagement
		var route:=u.goals.duplicate()
		var index:=u.leg
		var house:=maxi(u.house_goal,u.garrison)
		var prone:=u.prone
		if reason in ["door","inside"]: check(house>=0,"a house was selected before adding men")
		check(b.buy(g,[0]),"a paid roster expansion")
		check(u.engagement==action and g.order_id==serial and u.leg==index and u.goals==route and u.prone==prone and maxi(u.garrison,u.house_goal)==house,"adding a squad preserves "+reason)
		b.adjust_roster(g,0,-1)
		check(g.arrivals.is_empty() and u.engagement==action and u.leg==index and u.goals==route and u.prone==prone,"cancelling a ticket preserves "+reason)
		Cmd.apply(b,Cmd.order([0],b.MOVE,PackedVector2Array([P])))
		b.quarters.prepare(b,g,u)
		check(g.order_id!=serial and not u.engagement and not u.prone and u.garrison<0 and u.house_goal<0 and u.goals!=route,"a new player order interrupts "+reason)

func entry_losses():
	for reason in ["near","human","distant","takeover","expired","aerial"]:
		var b:=field()
		var g:=b.groups[0]
		var r:=b.reinforcements
		b.pilot[0]=reason!="human"
		b.front.linked[0].fill(1)
		b.money[0]=2000.
		g.replenish=true
		var entry:=g.entry
		var start:=entry+Vector2(4,0)
		b.time=25
		var u:=add(b,0,0,P if reason=="distant" else start)
		var loss:=u.pos
		u.hp=0.
		b.recover()
		g.mode=b.ADVANCE
		var order:=g.order_id
		if reason=="takeover": Cmd.control(b,0,false)
		if reason=="expired": b.time+=r.ENTRY_ALERT
		var funds:float=b.money[0]
		var pos:Vector2=r.safe_slot(b,g,B.Catalog.HIND if reason=="aerial" else 0,start)
		if reason=="near":
			check(pos.x==start.x and absf(pos.y-entry.y)<=81. and pos.distance_to(loss)>36.,"move along the same entrance, away from a recent loss")
		else:
			check(pos==start,"the normal gate position applies for "+reason)
		b.time=ceili(b.time/25.)*25
		r.purchase(b)
		check(g.arrivals.size()==1 and is_equal_approx(funds-b.money[0],float(r.price(b,0))),"do not delay or change payment under "+reason)
		r.admit_wave(b,g)
		check(g.arrivals.is_empty() and g.units.size()==1 and g.entry==entry and g.order_id==order,"entry does not change a mission or its home gate")
		if reason=="near":
			var arrived:=g.units[0]
			check(absf(arrived.pos.x-entry.x)<8. and arrived.pos.distance_to(loss)>36.,"the physical replacement arrives at the safe part of the gate")
			g.vacancies.append(g.Slot.new(1,0,true))
			check(g.staged==1,"a lone replacement is ready to form a wave")
			r.assemble(b,g)
			check(g.staged==0 and not arrived.staging,"do not wait for a partner under fire")

func long_lines():
	var b:=field()
	var c:=field(0,[{"kind":"house","at":[398,400],"size":[24,230,12]}])
	var start:=Vector2(0,400)
	var open:=B.Deployment.open_lines(b,0,start)
	var screened:=B.Deployment.open_lines(c,0,start)
	check(open>0 and screened<open,"intervening structures reduce long firing lanes")
	add(b,1,2,Vector2(705,400))
	check(B.Deployment.open_lines(b,0,start)==open,"unreported armour cannot affect the estimate")
	check(B.Deployment.open_lines(b,1,Vector2(800,400))==open,"opposite entrances use the same geometry")

func learned_decisions():
	var from_disk:=B.Infantry.load_policy()
	check(from_disk.size()==3 and from_disk==B.Infantry.defaults,"the shipped policy is complete")
	var valid:={"schema":"infantry-1"}
	for head in B.Infantry.WIDTHS:
		var w:=[]
		w.resize(B.Infantry.WIDTHS[head])
		w.fill(0.)
		w[0]=1.
		valid[head]=w
	for bad in [null,{},{"schema":"infantry-2"}]:
		check(B.Infantry.validate(bad).is_empty(),"reject unknown policy data")
	for key in B.Infantry.WIDTHS:
		for value in [INF,NAN,11.,true,"0",null]:
			var bad:=valid.duplicate(true)
			bad[key][0]=value
			check(B.Infantry.validate(bad).is_empty(),"invalid "+key+" rejects entire bundle")
		var short:=valid.duplicate(true)
		short[key].pop_back()
		check(B.Infantry.validate(short).is_empty(),"reject truncated "+key)
	var before:=field()
	var after:=field()
	var x:=PackedFloat32Array([1.,0.,0.,0.,0.,0.,0.,0.,0.,0.])
	for sign_value in [1.,-1.]:
		for key in B.Infantry.WIDTHS: valid[key][0]=sign_value
		before.infantry.weights=B.Infantry.validate(valid)
		check(before.infantry.stay(0,x)==(sign_value>0),"the order head selects the mission")
		check(before.infantry.post(0,x)==sign_value,"the post head scores a building")
		check(before.infantry.entry(x.slice(0,6))==sign_value,"the entry head ranks a gate")
		check(after.infantry.weights==from_disk,"independent trial leaves other matches untouched")
	before.infantry.weights={}
	check(before.infantry.entry(x.slice(0,6))==0. and before.infantry.post(0,x)==0. and before.infantry.stay(0,x),"missing model has deterministic defaults")

func field_decisions():
	var policy:=B.FieldPolicy.new()
	var valid:={"schema":"infantry-field-1"}
	check(policy.weights.size()==3 and B.FieldPolicy.load_policy()==policy.weights,"complete opening model in the build")
	for head in B.FieldPolicy.WIDTHS:
		var coeff:=[]
		coeff.resize(B.FieldPolicy.WIDTHS[head])
		coeff.fill(0.)
		coeff[0]=4.
		valid[head]=coeff
	check(B.FieldPolicy.validate(valid).size()==3,"accept complete opening policy")
	for head in B.FieldPolicy.WIDTHS:
		for invalid in [true,INF,NAN,10.5,"1",null]:
			var data:=valid.duplicate(true)
			data[head][0]=invalid
			check(B.FieldPolicy.validate(data).is_empty(),"reject invalid field "+head)
		var bad:=valid.duplicate(true)
		bad[head].pop_back()
		check(B.FieldPolicy.validate(bad).is_empty(),"reject truncated field "+head)
		var original:=PackedFloat32Array()
		original.resize(B.FieldPolicy.WIDTHS[head])
		var alternative:=original.duplicate()
		alternative[0]=1.
		var rows:=[original,alternative]
		var options:=[41,38]
		var bias:=PackedFloat32Array([1.,0.])
		policy.weights={}
		check(policy.select(null,head,0,0,options,rows,bias)==0,"no residual preserves original "+head)
		policy.weights=B.FieldPolicy.validate(valid)
		check(policy.select(null,head,0,0,options,rows,bias)==1,"bounded learned decision "+head)
		bias[0]=2.
		check(policy.select(null,head,0,0,options,rows,bias)==0,"margin ties keep prior "+head)
	var b:=field()
	var target:=add(b,1,0,P)
	b.time=90
	check(policy.contacts(b,0).is_empty(),"no positions from the opposing side")
	spot(b,target)
	b.time+=1
	target.seen=b.time
	check(policy.contacts(b,0)==[P],"current report used for planning")
	b.time+=1
	check(policy.contacts(b,0).is_empty() and policy.contacts(b,1).is_empty(),"observations cleared between rounds and teams")

func _init():
	field_decisions()
	learned_decisions()
	long_lines()
	entry_losses()
	roster_changes()
	reserve_window()
	watch_limits()
	pursuit()
	departures()
	flicker()
	vacancy()
	arriving()
	watch()
	limits()
	print("INFANTRY_ORDERS checks ",checks," failures ",failures)
	quit(int(failures>0))
