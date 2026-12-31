extends RefCounted
# One shared treasury. The neural policy expresses a spending plan, never
# creates funds, changes a price, or grants access to the other side's ledger.
const Era=preload("res://sim/eras.gd")
const C=preload("res://sim/air_catalog.gd")
const SCHEMA:="procurement-1"
const WIDTHS:=[24,12,8,8]
const SIZE:=(24+1)*12+(12+1)*8+(8+1)*8
enum { AIR, SERVICE, SAVE, QUALITY, HEAVY, SORTIE, REFILL, ESCORT }
var policy:=[PackedFloat32Array(),PackedFloat32Array()]
var plans:=[{},{}]
var observations:=[PackedFloat32Array(),PackedFloat32Array()]
var calls:=[0,0]
var waited:=[0,0]
var consecutive:=[0,0]
var fills:=[0,0]
var skipped:=[{},{}]
var available:=false
var checkpoint:="rules"

static func valid(cfg) -> bool:
	if not cfg is Dictionary or cfg.get("schema")!=SCHEMA: return false
	if not cfg.get("shape") is Array or cfg.shape.size()!=WIDTHS.size(): return false
	for i in WIDTHS.size():
		if cfg.shape[i]!=WIDTHS[i]: return false
	if not cfg.get("weights") is Array or cfg.weights.size()!=SIZE: return false
	for v in cfg.weights:
		if not (v is float or v is int) or not is_finite(v) or absf(v)>8.: return false
	return true

func install(cfg) -> bool:
	if not valid(cfg): return false
	var w:=PackedFloat32Array(cfg.weights)
	for t in 2: policy[t]=w
	checkpoint=cfg.get("label",SCHEMA)
	available=true
	return true

static func infer(w:PackedFloat32Array,x:PackedFloat32Array) -> PackedFloat32Array:
	var k:=0
	for layer in 3:
		var y:=PackedFloat32Array()
		y.resize(WIDTHS[layer+1])
		for j in y.size():
			var value:=w[k+x.size()]
			for i in x.size():
				value+=x[i]*w[k+i]
			k+=x.size()+1
			y[j]=tanh(value)
		x=y
	return x

func observe(b,t:int) -> PackedFloat32Array:
	var forces:=0
	var arrivals:=0
	var arrears:=0.
	var repairs:=0.
	var isolated:=0
	var contact:=0
	var shortage:=0
	var away:=0
	var aa:=0
	var premium:=0
	var power:=0.
	var income:float=(180.+1080.*b.heat)*b.income
	var air=b.air
	var capital:float=b.money[t]+air.stats[t].spent
	for g in b.groups:
		if g.team!=t: continue
		capital+=b.cost(g.roster)+g.spent
		if not g.alive: continue
		arrivals+=g.arrivals.size()
		if g.replenish: arrears+=b.Reinforcements.debt(b,g)
		for u in g.units:
			if u.hp<=0: continue
			forces+=1
			if u.state==0 and not g.retreat: power+=u.people.effective(u)
			else: away+=1
			if u.isolated: isolated+=1
			if u.model.era==Era.LATE: premium+=1
			if u.defence: aa+=1
			if u.engaged_until>=b.time or u.response>=b.time: contact+=1
			if u.ammo_level()<30.: shortage+=1
			if g.replenish: repairs+=b.Rotation.quote(b,u)
	var enemy:=0
	var armour:=0
	var threat:=0
	for v in b.living:
		if v.team==t or v.seen<b.time or v.hp<=0: continue
		enemy+=1
		if v.model.k==2: armour+=1+int(v.model.era==Era.LATE)
		if v.defence: threat+=1
	var missing:=0
	var planes:=0
	for f in air.crews[t]:
		planes+=f.alive()
		missing+=C.FORMATION-f.alive()
	var n:=float(maxi(1,forces))
	return PackedFloat32Array([
		minf(1.,b.money[t]/900.),minf(1.,income/1450.),b.heat,minf(1.,forces/80.),
		minf(1.,arrivals/20.),power/n,away/n,isolated/n,
		contact/n,shortage/n,minf(1.,arrears/480.),minf(1.,repairs/180.),
		premium/n,minf(1.,aa*14./n),minf(1.,air.stats[t].spent/maxf(1.,capital)*3.),minf(1.,planes/8.),
		minf(1.,missing/5.),minf(1.,air.enemies[t].size()*.25),minf(1.,air.clashes[t].size()*.1),
		minf(1.,armour/float(maxi(1,enemy))),minf(1.,threat/3.),
		clampf((b.scores[1-t]-b.scores[t])/200.,-1.,1.),
		(b.owner.count(1-t)-b.owner.count(t))/float(maxi(1,b.owner.size())),minf(1.,b.time/1500.)])

func decide(b,t:int):
	var w:PackedFloat32Array=policy[t]
	if b.deathmatch or not b.pilot[t] or w.is_empty() or b.map.extent<600 or not b.air.auto_enabled:
		plans[t]={}
		return
	var x:=observe(b,t)
	var a:=infer(w,x)
	observations[t]=x
	calls[t]+=1
	plans[t]={"air":.25+.08*a[AIR],"floor":roundi(114.+74.*a[SERVICE]),
		"service":roundi(124.+92.*a[SERVICE]),"save":roundi(73.+72.*a[SAVE]),
		"quality":.5+.5*a[QUALITY],"heavy":a[HEAVY],"sortie":a[SORTIE],
		"refill":a[REFILL],"escort":a[ESCORT],"armour":x[19],"raid":x[17],
		"stress":clampf(x[10]+x[11]+x[7],0.,1.),"outputs":a}

func current(b,t:int) -> Dictionary:
	return plans[t] if not b.deathmatch and b.pilot[t] and b.air.auto_enabled else {}

# Saving for a more useful pack is bounded by two planning windows and
# cannot hold up a side without an army. Service itself never needs a permit.
func hold(t:int,money:int,minimum:int,land:int) -> bool:
	var p:Dictionary=plans[t]
	if not p.is_empty() and land>=15 and money<minimum+p.save and consecutive[t]<2:
		consecutive[t]+=1
		waited[t]+=1
		return true
	consecutive[t]=0
	return false

static func cheapest(ids:Array) -> Array:
	var values:=[]
	for id in ids: values.append(Era.sku(id,Era.EARLY))
	return values

# Start with a legal pack at its real lowest cost. Rank individual upgrades
# inside the remaining budget. Every accepted SKU is paid and retained.
func equip(b,t:int,ids:Array,budget:int,serial:int):
	if b.deathmatch: return
	var p:Dictionary=plans[t]
	var options:=[]
	var cash:int=budget
	for j in ids.size():
		var id:int=ids[j]%Era.COUNT
		var m:Dictionary=b.data.units[id]
		ids[j]=Era.sku(id,Era.EARLY)
		cash-=b.data.units[ids[j]].price
		var weight:float=p.quality+.26*(float((j*7+serial*3)%11)/10.-.5)
		if m.k==2 or id in [1,7,11,18]:
			weight+=.23*p.heavy+.26*p.armour+.1
		elif m.k==4: weight+=.12*p.heavy
		elif m.k==5: weight-=.21
		elif m.k==0: weight-=.10+.14*p.heavy
		if id in [C.SAM,C.GUN]: weight+=.24*p.escort+.22*p.raid
		if weight>.14: options.append([weight,j,Era.MID])
		if weight>.56: options.append([weight-.36,j,Era.LATE])
	options.sort_custom(func(a,d):return a[0]>d[0] or (a[0]==d[0] and a[1]<d[1]))
	for choice in options:
		var j:int=choice[1]
		var target:=Era.sku(ids[j],choice[2])
		var extra:int=b.data.units[target].price-b.data.units[ids[j]].price
		if extra>cash: continue
		cash-=extra
		ids[j]=target

# Auto-replacement keeps the lost variant. On a cash shortage the AI can
# fill a cheaper hole first or defer one window to fund urgent service.
func replacement(b,g) -> int:
	if b.deathmatch: return -1
	var p:=current(b,g.team)
	if p.is_empty(): return 0
	var cash:float=b.money[g.account]
	var ledgers:Dictionary=skipped[g.team]
	var deferred:int=ledgers.get(g.id,0)
	var floor_cost:=0.
	if deferred==0 and g.units.size()>3:
		floor_cost=maxf(0.,(.55-p.refill)*p.service*p.stress)
	var pick:=-1
	var best:=-INF
	for i in g.vacancies.size():
		var m:Dictionary=b.data.units[g.vacancies[i].sku]
		if cash<b.Reinforcements.price(b,g.vacancies[i].sku)+floor_cost: continue
		var value:float=.5*p.refill*(m.price/100.-.4)-.055*i
		if m.k==5: value+=p.stress*.75
		if m.k==2 or m.id==7: value+=.35*p.armour
		if m.id in [C.GUN,C.SAM]: value+=.51*p.raid
		if deferred>0 and i==0: value+=2.
		if value>best:
			best=value
			pick=i
	if pick>=0:
		fills[g.team]+=1
		if pick==0: ledgers.erase(g.id)
		else: ledgers[g.id]=1
	else: ledgers[g.id]=1
	return pick
