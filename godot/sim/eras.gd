extends RefCounted
const Pace=preload("res://sim/pace.gd")
# These are balance ratings for the RTS, not millimetres of steel or a
# historical equipment inventory. Model.id is the art/role slot, .sku is the
# permanent procurement identity. Legacy queues use 0..20 (the eighties).
const EARLY:=0
const MID:=1
const LATE:=2
const LABELS:=["70s","80s","90s"]
const COUNT:=21
const SIDE_SIZE:=COUNT*3
const TOTAL:=SIDE_SIZE*2
const NATO=preload("res://sim/nato.gd")
const START:=[COUNT,0,COUNT*2]
const PRICES:=[.70,1.,1.54]
const NAMES:=[
	["AKM","AK-74","AK-74M"],["BMP-1","BMP-2","BMP-2D+"],["T-72A","T-72B","T-90"],
	["BRDM-2","BRDM-2M","BRDM-R"],["2S3","2S3M","2S19"],["Ural-375","Ural-4320","Ural-43M"],
	["RPK","RPK-74","RPK-74M"],["9K111","9K111M","9K135"],["BTR-70","BTR-80","BTR-80A"],
	["BMP-1P","BMP-3","BMP-3M"],["T-62","T-62M","T-62MV+"],["T-80","T-80U","T-80UK"],
	["BRM-1","BRM-1K","BRM-3K"],["PT-76","PT-76B","PT-76B+"],["2S1","2S1M","2S1+"],
	["2S7","2S7M","2S7M+"],["MT-LB","MT-LBV","MT-LB+"],["ZiL-131","ZiL-131N","ZiL-131+"],
	["Mi-24D","Mi-24P","Mi-24VP"],["ZSU-23","ZSU-23M","ZSU-23M4"],["9K33","9K33M3","9K330"]]
# Front, sides, rear, roof. Columns follow the era picker.
const PROTECTION:=[
	[[0,0,0,0],[0,0,0,0],[0,0,0,0]], [[14,7,5,3],[19,10,6,4],[29,17,10,7]],
	[[52,23,14,9],[76,36,19,12],[105,50,26,17]], [[6,4,3,2],[9,6,4,3],[12,8,5,4]],
	[[10,6,5,3],[13,9,7,4],[20,13,9,6]], [[0,0,0,0],[0,0,0,0],[2,1,1,0]],
	[[0,0,0,0],[0,0,0,0],[0,0,0,0]], [[0,0,0,0],[0,0,0,0],[0,0,0,0]],
	[[8,5,3,2],[12,7,5,3],[17,11,7,5]], [[15,8,5,3],[27,14,8,5],[40,22,14,7]],
	[[38,18,11,7],[53,25,14,9],[64,31,17,11]], [[59,26,14,10],[86,40,21,13],[113,54,29,18]],
	[[12,7,4,3],[16,10,6,4],[28,16,9,6]], [[6,4,3,2],[9,6,4,2],[13,8,5,4]],
	[[7,4,3,2],[10,6,5,3],[13,8,6,4]], [[6,4,3,2],[9,6,4,2],[12,8,5,4]],
	[[8,5,3,2],[11,7,5,3],[15,9,7,5]], [[0,0,0,0],[0,0,0,0],[1,1,1,0]],
	[[6,4,3,2],[11,7,5,3],[16,10,7,4]], [[8,5,4,3],[11,7,5,4],[17,11,8,5]],
	[[5,4,2,2],[9,6,4,3],[19,12,9,6]]]
const PEN:={"rifle":[1.,1.4,1.7],"mg":[1.9,2.4,2.85],"hmg":[5.,7.5,10.],
	"auto":[13.,21.,31.],"light":[20.,30.,44.],"cannon":[59.,87.,119.],
	"rocket":[46.,78.,99.],"missile":[65.,95.,134.],"shell":[6.,9.,13.]}
const GUNS:={2:[59,87,119],9:[30,43,63],10:[43,60,72],11:[65,95,127],12:[23,34,36],13:[21,29,39]}
const WARHEADS:={1:[53,83,109],7:[65,95,134],18:[56,91,126]}
const WEAPON_NAMES:={
	0:[["AKM","RPG-7","RPK","AKMS"],[],["AK-74M","RPG-7V","RPK-74M","AKS-74U"]],
	1:[["2A28 73mm","9M14","PKT"],[],["2A42 30mm","9M113M","PKT"]],
	2:[["2A46 125mm","PKT","NSVT"],[],["2A46M 125mm","PKT","NSVT"]],
	4:[["2A33 152mm","PKT"],[],["2A64 152mm","PKT"]],
	6:[["RPK","AKMS"],[],["RPK-74M","AKS-74U"]],
	7:[["9M111","AKMS"],["9M111M","AKS-74"],["9M133","AKS-74U"]],
	8:[[],[],["2A72 30mm","PKT"]],9:[["2A28 73mm","PKT","PKT"],[],[]],
	12:[[],[],["2A72 30mm","PKT"]],
	18:[["Yak-B 12.7","9M17P"],[],["GSh-23L","9M120"]],
	20:[["9M33"],["9M33M3"],["9M330"]]}

# Accept an existing SKU for era comparisons without losing its side.
static func sku(id:int,era:int,nato:=false) -> int:
	return (SIDE_SIZE if nato or id>=SIDE_SIZE else 0)+START[clampi(era,0,2)]+id%COUNT

static func setup(data:Dictionary,ballistics):
	var base:Array=data.units.duplicate(true)
	data.units=[]
	for era in [MID,EARLY,LATE]:
		for original in base:
			var m:Dictionary=original.duplicate(true)
			var id:int=m.id
			m.sku=sku(id,era)
			m.nato=false
			m.era=era
			m.name=NAMES[id][era].strip_edges()
			if id==18 and era==EARLY: m.note="低空伴随，重机枪与反装甲导弹"
			if id==1 and era==EARLY: m.note="轻炮与导弹伴随，停稳再射击"
			if id==8 and era==LATE: m.note="轮式机动，机炮压制轻装甲"
			m.armour=PackedFloat32Array(PROTECTION[id][era])
			m.reactive=0
			if id in [2,11] and era>EARLY: m.reactive=1 if era==MID else 3
			if id==10 and era==LATE: m.reactive=1
			var price:float=PRICES[era]
			if m.k==0 or m.k==5: price=lerpf(price,1.,.34)
			m.price=maxi(m.wage*m.seats+1,roundi(original.price*price))
			m.equipment=m.price-m.wage*m.seats
			m.sight=roundi(Pace.units(m.sight*10.)*[.81,1.,1.22][era])
			if m.k!=0:
				m.hp=roundi(m.hp*[.94,1.,1.08][era])
			m.hp*=Pace.UNIT_HP if id==18 else Pace.GROUND_HP[m.k]
			if m.k==4: m.spread*=[1.21,1.,.78][era]
			if id==20: m.at_capacity=[4,6,8][era]
			if id==18: m.at_capacity=[4,4,6][era]
			if id==9 and era==EARLY: m.weapons.resize(2)
			m.range=0.
			m.directRange=0.
			m.min_cost=INF
			for j in m.weapons.size():
				var w:Dictionary=m.weapons[j]
				if WEAPON_NAMES.has(id) and j<WEAPON_NAMES[id][era].size(): w.name=WEAPON_NAMES[id][era][j]
				if j==0:
					# Swaps use the same metre table as the original mount.
					# Apply the era coefficient once, below, to both versions.
					if id in [1,9] and era==EARLY: swap_weapon(w,"light",14.,2.9,ballistics.METRES[12][0],ballistics)
					if id==8 and era==LATE: swap_weapon(w,"auto",12.,1.82,ballistics.METRES[9][1],ballistics)
					if id==12 and era==LATE: swap_weapon(w,"auto",13.,1.65,ballistics.METRES[9][1],ballistics)
					if id==18 and era==EARLY: swap_weapon(w,"hmg",10.,1.55,1310.,ballistics)
				if j==1 and id==9 and era==EARLY: swap_weapon(w,"mg",5.,1.42,ballistics.METRES[9][2],ballistics)
				w.pen=float(PEN[w.kind][era])
				if j==0 and GUNS.has(id): w.pen=float(GUNS[id][era])
				if w.anti_tank and WARHEADS.has(id): w.pen=float(WARHEADS[id][era])
				w.chemical=w.anti_tank or (w.kind=="light" and id in [1,9,12])
				w.tandem=w.chemical and era==LATE and w.kind=="missile"
				w.era=era
				if not w.indirect:
					w.accuracy=clampf(w.accuracy*[.84,1.,1.11][era],.05,.955)
				w.cycle*= [1.14,1.,.89][era]
				w.range=roundf(w.range*[.84,1.,1.16][era])
				if not w.anti_tank: m.min_cost=minf(m.min_cost,w.cost)
				m.range=maxf(m.range,w.range)
				if not w.indirect and not w.get("air_only",false): m.directRange=maxf(m.directRange,w.range)
			data.units.append(m)
	NATO.append(data)

static func swap_weapon(w:Dictionary,kind:String,dmg:float,cycle:float,metres:float,b):
	w.kind=kind
	w.vs=b.MATCHUPS[kind]
	w.damage=dmg
	w.cycle=cycle
	w.range=Pace.units(metres)
	w.cost=b.COST[kind]
	w.trace=[1,0,.17] if kind=="light" else [4,.065,.12]

# Budget a whole purchased pack. Preserve the chosen identities on replenishment.
static func fit(b,t:int,ids:Array,budget:int,sequence:int):
	if b.map.extent<600 or not b.pilot[t]: return
	var available:=budget
	var armour_seen:=false
	for u in b.living:
		if u.team!=t and u.seen>=b.time and u.model.k==2 and u.model.era==LATE:
			armour_seen=true
			break
	for j in ids.size():
		var m:Dictionary=b.data.units[ids[j]]
		var economy:bool=available<360 and (j+sequence)%2==1
		if economy or (j+sequence*3)%7==3:
			ids[j]=sku(m.sku,EARLY)
		available-=int(b.data.units[ids[j]].price)
	for j in ids.size():
		var m:Dictionary=b.data.units[ids[j]]
		if m.k==5: continue
		if (j+sequence)%4!=0 and not (armour_seen and m.id in [1,2,7,11]): continue
		var elite:=sku(m.sku,LATE)
		var extra:int=b.data.units[elite].price-m.price
		if extra<=available:
			available-=extra
			ids[j]=elite
