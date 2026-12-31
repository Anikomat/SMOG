extends RefCounted
# A decision is one real ten-slot package. Two complementary packages also
# form each twenty-slot roster used by the manual kit browser and fixtures.
const Era=preload("res://sim/eras.gd")
const Transport=preload("res://sim/transport.gd")
const PATH:="res://assets/formation_policy.json"
const SCHEMA:="formation-2"
const SIZE:=10
const COUNT:=18
const CONTEXT:=["bias","cash","mass","cover","gap","armour","infantry","air","guns","tanks","foot","engaged","score","bridge","rate","heat","trip","rough_trip"]
const N:=18
const REPEAT:=.42
const BATTERY_DEMAND:=1.4
var battery_weight:=[BATTERY_DEMAND,BATTERY_DEMAND]
const SAVE_TICKS:=120
var gun_price:=99999
var guns:=PackedInt32Array()
var save_until:=[-1,-1]
var retry_at:=[-1,-1]
enum { LEGACY, RULES, NETWORK, EXPLORE }
var modes:=[NETWORK,NETWORK]
var weights:=PackedFloat32Array()
var label:="rules"
var calls:=[0,0]
var last:=[-1,-1]
var picks:=[[],[]]
var record:=false
var samples:=[]
var random:=[RandomNumberGenerator.new(),RandomNumberGenerator.new()]
var deck:=[[],[]]
var base:=[]
var prices:=PackedInt32Array()
var min_price:=0

func _init():
	assert(CONTEXT.size()==N)
	if FileAccess.file_exists(PATH): load_policy(PATH)

func load_policy(path:String) -> bool:
	if not FileAccess.file_exists(path): return false
	var data=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or data.get("schema")!=SCHEMA or data.get("features")!=CONTEXT: return false
	var w=data.get("weights")
	if not w is Array or w.size()!=COUNT*N: return false
	for x in w:
		if not (x is float or x is int) or not is_finite(x) or absf(x)>12.: return false
	weights=PackedFloat32Array(w)
	label=str(data.get("label","fitted"))
	return true

static func pack(data:Dictionary,choice:int,era:int) -> Array:
	var start:=(choice%2)*SIZE
	var kits:Array=data.formations[choice/2].kinds
	var ids:=[]
	for j in range(start,start+SIZE): ids.append(Era.sku(kits[j],era))
	return ids

static func capacity(data:Dictionary,ids:Array) -> Vector2i:
	var slots:=Vector2i.ZERO
	for id in ids:
		var m:Dictionary=data.units[id]
		if m.k==0: slots.x+=1
		elif m.id in Transport.CARRIERS: slots.y+=1
	return slots

func prepare(b):
	if base.size()==COUNT: return
	min_price=99999
	for choice in COUNT:
		var ids:=pack(b.data,choice,Era.EARLY)
		base.append(ids)
		prices.append(b.cost(ids))
		min_price=mini(min_price,prices[choice])
		var count:=0
		for sku in ids:
			if b.data.units[sku].k==4: count+=1
		guns.append(count)
		if count: gun_price=mini(gun_price,prices[choice])

# All contextual features are available to the same side in normal play.
func features(b,s:int,budget:int,roles:Array,seen:Array,engaged:int,rough:float,gate:int) -> PackedFloat32Array:
	var n:=maxf(1.,roles.reduce(func(x,y):return x+y,0))
	var m:=maxf(1.,seen.reduce(func(x,y):return x+y,0))
	var entry:Array=b.data.entries[s][gate]
	var origin:=Vector2(entry[0],entry[1])
	var bridge:=0.
	var reach:=1.
	for i in b.points.size():
		if not b.point_masks[i] or b.owner[i]==s: continue
		var point:Vector2=b.points[i]
		reach=minf(reach,origin.distance_to(point)/b.map.extent)
		if not b.map.traversable(origin,point): bridge+=.35
	# Two equal normalized gaps on 10 and 20 km maps cost very different
	# amounts of time. Only public terrain and the selected gate enter this.
	var trip:=clampf((reach*b.map.extent-420.)/400.,-1.,1.)
	return PackedFloat32Array([1.,clampf((budget-480.)/520.,-1.,1.),minf(1.,(n-1.)/48.),
		rough,reach,seen[2]/m,seen[0]/m,minf(1.,b.air.enemies[s].size()*.25),
		minf(1.,roles[4]*6./n),minf(1.,roles[2]*3./n),minf(1.,roles[0]*2./n),
		engaged/n,clampf((b.scores[1-s]-b.scores[s])/90.,-1.,1.),minf(1.,bridge),minf(1.,b.income*.5),b.heat,trip,trip*rough])

static func prior(choice:int,x:PackedFloat32Array) -> float:
	var bias:float=[.0,.18,.04,.04,.08,.0,-.16,-.22,.05][choice/2]
	match choice/2:
		0: bias+=.2*x[3]-.18*x[10]
		1: bias+=.15*x[3]
		2,6: bias+=.26*x[0]+.45*x[5]-.36*x[9]-.21*x[3]
		3: bias+=.91*x[5]+.16*x[13]
		4: bias+=.51*x[3]-.12*x[10]
		5: bias+=.22*x[4]+.26*x[13]+.1*(1.-x[2])
		7: bias+=.39*x[2]+.24*x[11]-.47*x[8]
		8: bias+=.23*x[12]-.18*x[1]
	return bias

# Arrivals count against the gun quota but cannot screen a battery yet.
# An isolated or retreating line needs relief before more rear support.
static func supported_guns(b,s:int,roles:Array) -> int:
	var guards:=0
	var supported:=false
	var minimum:int=16*(1+roles[4])
	if roles[0]+roles[1]+roles[2]+roles[3]<minimum: return 0
	for g in b.groups:
		if g.team!=s or not g.alive or g.cut or g.retreat: continue
		if g.feed and g.stock>=18.: supported=true
		for u in g.units:
			if u.staging or (u.state!=0 and not u.freight) or u.isolated or u.hp<u.model.hp*.45: continue
			if u.role==5:
				if g.feed and u.cargo>=18.: supported=true
			elif u.role<4 and not u.defence and not u.aerial and u.ammo_level()>=30.:
				guards+=1
	return maxi(0,guards/16-roles[4]) if supported else 0

func select(b,s:int,budget:int,roles:Array,seen:Array,engaged:int,rough:float,gate:int) -> int:
	prepare(b)
	var legal:=[]
	for i in COUNT:
		if prices[i]<=budget: legal.append(i)
	if legal.is_empty(): return -1
	var x:=features(b,s,budget,roles,seen,engaged,rough,gate)
	var capacity:=supported_guns(b,s,roles) if battery_weight[s]>0. and modes[s]!=EXPLORE else 0
	var need:=capacity>0
	# Service and air reserves have already been protected. Wait at most
	# one short window for the cheapest mixed gun kit, never a whole wave.
	if need and budget<gun_price and b.time>=retry_at[s] and gun_price-budget<=.6*b.income*SAVE_TICKS:
		if save_until[s]<0: save_until[s]=b.time+SAVE_TICKS
		if b.time<save_until[s]: return -1
		retry_at[s]=b.time+SAVE_TICKS
	var saved:bool=need and save_until[s]>=0 and budget>=gun_price
	save_until[s]=-1
	var pick:=-1
	var best:=-INF
	for i in legal:
		var value:=prior(i,x)
		if guns[i]>0 and guns[i]<=capacity:
			value+=battery_weight[s]*(1.+.14*x[15])*(1. if guns[i]>=2 else .72)
			if saved: value+=1.
		if modes[s]==NETWORK and not weights.is_empty():
			for k in N: value+=weights[i*N+k]*x[k]
		if last[s]>=0 and last[s]/2==i/2: value-=REPEAT
		if value>best:
			best=value
			pick=i
	if modes[s]==EXPLORE:
		var forced:int=deck[s].pop_front() if not deck[s].is_empty() else -1
		pick=forced if legal.has(forced) else legal[random[s].randi_range(0,legal.size()-1)]
	if record: samples.append([b.time,s,Array(x),legal,pick,last[s]])
	calls[s]+=1
	last[s]=pick
	if record: picks[s].append(pick)
	return pick

# Offer affordable variants only. For maps without the economy head, lift
# the mid-era slots individually, never go above the treasury.
func equip(b,s:int,ids:Array,budget:int,serial:int):
	var remaining:int=budget-b.cost(ids)
	for j in ids.size():
		var target:=Era.sku(ids[j],Era.MID)
		var extra:int=b.data.units[target].price-b.data.units[ids[j]].price
		if extra<=remaining:
			ids[j]=target
			remaining-=extra
	b.Eras.fit(b,s,ids,budget,serial)
