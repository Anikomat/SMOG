extends RefCounted
const Catalog=preload("res://sim/air_catalog.gd")
const Economy=preload("res://sim/economy.gd")
var economy:=Economy.new()
const Jet=preload("res://sim/airframe.gd")
const PATH:="res://assets/air_policy.json"
const INPUT:=21
const HIDDEN:=8
const SIZE:=(INPUT+2)*HIDDEN+1
const VERSION:="air-sector-3"
var policy:=[PackedFloat32Array(),PackedFloat32Array()]
var calls:=[0,0]
var orders:=[0,0]
var purchases:=[0,0]
var packs:=[0,0]
var next_buy:=[0,0]
var available:=false
var checkpoint:="rules"

func _init():
	if not FileAccess.file_exists(PATH): return
	var cfg=JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not valid(cfg):
		push_warning("Invalid air checkpoint, using air task rules")
		return
	checkpoint=cfg.get("label",VERSION)
	if cfg.has("economy") and not economy.install(cfg.economy):
		push_warning("Invalid economic policy, using the default joint budget")
	for team in 2: policy[team]=PackedFloat32Array(cfg.weights)
	available=true

static func valid(cfg) -> bool:
	if not cfg is Dictionary or cfg.get("schema")!=VERSION: return false
	if not cfg.get("weights") is Array or cfg.weights.size()!=SIZE: return false
	for x in cfg.weights:
		if not (x is float or x is int) or not is_finite(x) or absf(x)>8.: return false
	return true

# The previous land model continues to buy a legal ten-slot combination.
# Fit the anti-air attachment into that budget, never replace logistics.
func augment(b,t:int,ids:Array,budget:int,mechanized:=false):
	if b.deathmatch or not b.pilot[t] or b.map.extent<600 or ids.size()<5: return
	var phase:int=packs[t]%4
	packs[t]+=1
	var threat:bool=not b.air.enemies[t].is_empty()
	var choices:=[Catalog.GUN,Catalog.HIND,Catalog.SAM,-1]
	var attachment:int=choices[phase]
	var tuning:=economy.current(b,t)
	if not tuning.is_empty():
		if threat and tuning.escort>-.35 and phase in [1,3]:
			attachment=Catalog.SAM if tuning.escort>.32 else Catalog.GUN
		elif not threat and phase==3 and tuning.escort>.36:
			attachment=Catalog.HIND
		elif not threat and phase==2 and tuning.escort<-.34:
			attachment=-1
	if threat and attachment<0: attachment=Catalog.GUN
	if attachment<0: return
	if not tuning.is_empty(): attachment=Economy.Era.sku(attachment,Economy.Era.EARLY)
	if mechanized: attachment=Economy.Era.sku(attachment,Economy.Era.EARLY)
	var lift:=Vector2i.ZERO
	if mechanized: lift=b.Deployment.Formation.capacity(b.data,ids)
	var margin:int=budget-b.cost(ids)
	var slot:=-1
	var best:=-INF
	for j in range(ids.size()-2,0,-1):
		var m:Dictionary=b.data.units[ids[j]]
		if m.k>=4: continue
		if mechanized:
			if m.id in b.transport.CARRIERS and lift.x>=lift.y: continue
			if m.k==0 and lift.x<=1: continue
			if m.k==3 and j==ids.size()-2: continue
		if m.price+margin<b.data.units[attachment].price: continue
		var score:=float(ids.count(ids[j]))+float(j)/ids.size()
		if score>best:
			best=score
			slot=j
	if slot>=0: ids[slot]=attachment

# Row-major tanh residual over legal (mission, sector) candidates. Observations
# are shared between the two sides and mirror depth at the friendly edge.
static func network(w:PackedFloat32Array,x:PackedFloat32Array) -> float:
	if w.is_empty(): return 0.
	var offset:=0
	var value:float=w[-1]
	for h in HIDDEN:
		var hidden:float=w[offset+INPUT]
		for i in INPUT: hidden+=w[offset+i]*x[i]
		value+=tanh(hidden)*w[(INPUT+1)*HIDDEN+h]
		offset+=INPUT+1
	return tanh(value)*1.45

func observation(b,air,t:int) -> Array:
	var fields:=[]
	for i in air.side*air.side:
		var x:=PackedFloat32Array()
		x.resize(INPUT)
		var point:Vector2=air.center(i)
		x[10]=(point.x if t==0 else air.extent-point.x)/air.extent
		x[11]=1.-absf(x[10]-.5)*2.
		x[16]=clampf((air.extent-800.)/800.,0.,1.)
		fields.append(x)
	for i in b.points.size():
		if not b.point_masks[i]: continue
		var x:PackedFloat32Array=fields[air.region(b.points[i])]
		x[7]=minf(1.,x[7]+(.32 if b.owner[i]==t else .55))
		if b.presence[i]==3: x[8]=1.
		fields[air.region(b.points[i])]=x
	for u in b.living:
		if u.hp<=0: continue
		var i:int=air.region(u.pos)
		if u.team==t:
			fields[i][5]=minf(1.,fields[i][5]+.074)
			if u.defence: fields[i][12]=minf(1.,fields[i][12]+.42)
		elif u.seen>=b.time and u.defence:
			fields[i][6]=minf(1.,fields[i][6]+(.72 if u.model.id==Catalog.SAM else .38))
	for v in air.enemies[t]:
		var i:int=air.region(v.pos)
		fields[i][3]=minf(1.,fields[i][3]+(.53 if v.fixed else .23))
		if v.fixed and v.kind==Catalog.STRIKER: fields[i][13]=1.
		var soon:Vector2=v.pos+v.velocity*Catalog.LOOKAHEAD
		if v.fixed and Catalog.is_inside(soon,air.extent):
			var j:int=air.region(soon)
			fields[j][14]=minf(1.,fields[j][14]+.67)
	for v in air.clashes[t]:
		var i:int=air.region(v.pos)
		fields[i][4]=minf(1.,fields[i][4]+.32)
	return fields

func choose(air,t:int,f,fields:Array,contacts_only:=false) -> Vector2i:
	var pair:=Vector2i(-1,-1)
	var best:=-INF
	for task in Catalog.JETS[f.kind].tasks:
		# Do not put every fighter on ground alert when there is no raid.
		if task==Catalog.INTERCEPT and f.kind==Catalog.FIGHTER and air.enemies[t].is_empty(): continue
		# One proposal per global mission. Reuse the network's local
		# features around the leading track, or around the patrol station.
		var global:=Catalog.global_task(task)
		var origin:Vector2=f.aircraft[0].pos if f.aircraft[0].active else air.station(f)
		var track=air.intruder(t,origin) if global else null
		var focus:int=air.region(track.pos if track else air.station(f))
		for n in (1 if global else fields.size()):
			var i:int=focus if global else n
			var sector:int=-1 if global else i
			var x:PackedFloat32Array=fields[i].duplicate()
			if contacts_only and task==Catalog.CAS and x[4]<=0.: continue
			x[task-1]=1.
			x[15]=float(f.task==task and sector==f.sector)
			x[18]=f.era*.5
			x[19]=f.aircraft[0].model.sensor/air.extent
			x[20]=float(f.kind==Catalog.INTERCEPTOR)
			x[17]=clampf(air.center(i).distance_to(f.aircraft[0].pos)/air.extent,0.,1.) if f.aircraft[0].active else x[10]
			for other in air.crews[t]:
				if f==other or other.alive()==0 or not other.task: continue
				if other.task==task and other.sector==sector: x[9]=minf(1.,x[9]+.82)
				elif task==Catalog.CAS and Catalog.global_task(other.task) and other.aircraft[0].active and air.region(other.aircraft[0].pos)==i: x[12]=minf(1.,x[12]+.48)
			var score:float=.45*x[7]+.52*x[5]+.48*x[8]-.72*x[6]-.93*x[9]+.46*x[15]
			match task:
				Catalog.CAP: score+=.53+x[11]*.72+.76*x[3]+.44*x[4]+.64*x[13]
				Catalog.INTERCEPT: score+=x[3]*1.6+x[14]*1.18+.92*x[13]+.45*(1.-x[10])
				Catalog.CAS:
					# A reported battery gives support aircraft a task. Escort
					# strength and hostile fighters still enter the decision.
					score+=x[4]*3.3+x[12]*.35+x[11]*.47-.71*x[3]
					if x[4]>0.: score+=1.45*x[6]
			score+=network(policy[t],x)
			calls[t]+=1
			if score>best:
				best=score
				pair=Vector2i(task,sector)
	return pair

# Both procurement passes share the same quote. A pending sortie must not
# lose its funding to the next land pack every time cash crosses that price.
# Cash is never moved to a second wallet. Emergency repairs can still spend it.
const AIR_SHARE:=.22
const LAND_FLOOR:=120
func offer(b,air,t:int) -> Dictionary:
	if b.deathmatch or b.time<next_buy[t] or not air.auto_enabled or not b.pilot[t] or air.extent<600.: return {}
	var land:=0
	var spent:float=air.stats[t].spent
	var resources:float=b.money[t]+spent
	for g in b.groups:
		if g.team!=t: continue
		resources+=b.cost(g.roster)+g.spent
		if g.alive: land+=g.units.size()+g.arrivals.size()
	if land<6: return {}
	var tuning:=economy.current(b,t)
	var limit:float=tuning.get("air",AIR_SHARE)
	var floor_cash:int=tuning.get("floor",LAND_FLOOR)
	var initiative:float=tuning.get("sortie",0.)
	var allowance:=floori(limit*resources-spent)
	var counts:=[0,0,0]
	var restore:={}
	var advanced:=false
	for f in air.crews[t]:
		var alive:int=f.alive()
		if f.era==2: advanced=true
		if alive>0: counts[f.kind]+=1
		var fee:=Catalog.spare(f.aircraft[0].model)
		if f.replenish and alive<Catalog.FORMATION and fee<=allowance and (restore.is_empty() or f.priority>restore.priority):
			restore={"price":fee,"replace":f.id,"priority":f.priority}
	var total:int=counts[0]+counts[1]+counts[2]
	var capacity:=mini(7,1+land/roundi(24.-initiative*7.))
	# Buy a first complementary mission before tying up all eligible funds
	# in one repeatedly depleted patrol or an unaffordable modernisation.
	# This uses the learned air ceiling and the normal ground cash floor.
	if total>0 and air.crews[t].size()==1 and counts[Catalog.STRIKER]==0 and land>=24 and (b.heat>.08 or not air.clashes[t].is_empty()):
		var price:int=Catalog.jet(Catalog.STRIKER,0).price
		if allowance<price: return restore
		var tier:=1 if initiative>.0 and allowance>=Catalog.JETS[Catalog.STRIKER].price and b.money[t]>=floor_cash+Catalog.JETS[Catalog.STRIKER].price else 0
		return {"price":Catalog.jet(Catalog.STRIKER,tier).price,"kind":Catalog.STRIKER,"era":tier}
	# Avoid recycling the same early flight after repeated losses.
	# Save one slot for a modern flight while a patrol is available.
	# A wiped air arm can always request the cheaper replacement first.
	if not advanced and total>=2 and land>=roundi(36.-initiative*13.) and total<capacity and counts[0]>0 and air.stats[t].lost>=roundi(2.-initiative*1.4):
		var upgrade:=Catalog.FIGHTER if counts[2]>0 or not air.enemies[t].is_empty() else Catalog.STRIKER
		var cost:int=Catalog.jet(upgrade,2).price
		if allowance<cost: return {}
		return {"price":cost,"kind":upgrade,"era":2}
	if not restore.is_empty() and (total==0 or initiative<.38 or total>=capacity): return restore
	if total>=capacity: return {}
	var kind:=Catalog.FIGHTER
	if counts[0]>0:
		if (not air.clashes[t].is_empty() or counts[1]>0) and counts[2]<counts[0]: kind=Catalog.STRIKER
		elif not air.enemies[t].is_empty() and counts[1]<counts[0]: kind=Catalog.INTERCEPTOR
		elif counts[2]<counts[0]: kind=Catalog.STRIKER
		elif counts[1]<counts[0]: kind=Catalog.INTERCEPTOR
	var cash:=mini(allowance,floori(b.money[t])-floor_cash)
	var era:=1
	if cash<Catalog.JETS[kind].price or initiative<-.49: era=0
	elif total>0 and cash>=Catalog.jet(kind,2).price and b.money[t]>760.-initiative*320.: era=2
	var fee:int=Catalog.jet(kind,era).price
	if allowance<fee: return restore
	return {"price":fee,"kind":kind,"era":era}

func reserve(b,t:int) -> int:
	var plan:=offer(b,b.air,t)
	return 0 if plan.is_empty() else int(economy.current(b,t).get("floor",LAND_FLOOR))+int(plan.price)

func procure(b,air,t:int):
	var plan:=offer(b,air,t)
	if plan.is_empty() or b.money[t]<int(economy.current(b,t).get("floor",LAND_FLOOR))+plan.price: return
	if plan.has("replace"):
		# The common scheduler settles this request, including its delay.
		return
	elif air.buy(b,t,plan.kind,false,plan.era)>=0:
		purchases[t]+=1
		next_buy[t]=b.time+70

func decide(b,air,t:int,can_buy:=true):
	if can_buy: procure(b,air,t)
	if air.crews[t].is_empty(): return
	var fields:=observation(b,air,t)
	for f in air.crews[t]:
		if f.alive()==0 or (f.manual and not b.pilot[t]): continue
		var status:int=f.status()
		if status in [Jet.ATTACK,Jet.EXTEND,Jet.PURSUE,Jet.RETURN,Jet.SERVICE]: continue
		if f.task and b.time-f.since<(45 if f.prepared() else 100): continue
		var choice:=choose(air,t,f,fields,b.deathmatch)
		if choice.x==f.task and choice.y==f.sector: continue
		if choice.x>0 and air.assign(b,t,f.id,choice.x,choice.y,false): orders[t]+=1
