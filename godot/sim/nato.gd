extends RefCounted
## Counterparts use the same role slots as the formation and fire policies.
## Columns are the game's 70s / 80s / 90s equipment bands.
const NAMES:=[
	["M16A1","M16A2","M16A4"],["Marder 1","M2","M2A2"],
	["M60A1","M1A1","M1A2"],["Lynx","LAV-25","LAV-25A1"],
	["M109A1","M109A3","M109A6"],["M35A2","M923","M923A2"],
	["M60 MG","M249","M249 PIP"],["TOW","TOW 2","TOW 2A"],
	["VAB","Fuchs","VAB T20"],["AMX-10P","Marder A2","Marder A3"],
	["Leopard 1","Leo 1A5","M60A3"],
	["Chieftain","Leopard 2","Leo 2A5"],
	["Scimitar","M3","M3A2"],["Scorpion","AMX-10RC","Centauro"],
	["M108","Abbott","M106A3"],["M110","M110A2","M110A2+"],
	["M548","M548A1","M548A3"],["M520","M977","M977A2"],
	["AH-1S","AH-64A","AH-64D"],["Gepard","Gepard A1","Gepard A2"],
	["M730","Roland 2","Roland 3"]]
const ARMS:=[
	["M16","M72 LAW","M60","CAR-15"],["M242 25mm","TOW","M240"],
	["M256 120mm","M240","M2HB"],["M242 25mm","M240"],
	["M185 155mm","M2HB"],[],["M249","CAR-15"],["BGM-71","CAR-15"],
	["M2HB","MG3"],["Rh 202 20mm","MG3"],["L7 105mm","MG3"],
	["Rh 120mm","MG3","MG3"],["M242 25mm","M240"],["105mm","7.62mm"],
	["105mm"],["M201 203mm"],[],[],["M230 30mm","Hellfire"],
	["KDA 35mm","35mm"],["Roland"]]
const EARLY:={1:["Rh 202 20mm","MILAN","MG3"],2:["M68 105mm","M73","M2HB"],
	3:["M2HB","M1919"],6:["M60","CAR-15"],9:["M693 20mm","AANF1"],
	11:["L11 120mm","L8","L37"],12:["RARDEN 30mm","L37"],13:["L23 76mm","L37"],
	18:["M134","TOW"],20:["MIM-72"]}
const LATE:={0:["M16A4","AT4","M249","M4"],4:["M284 155mm","M2HB"],
	6:["M249","M4"],7:["BGM-71E","M4"],8:["M693 20mm","AANF1"],14:["107mm"]}
# Faction tuning uses the already calibrated same-era weapon, including
# damage profile, tracer, ammunition class and penetration together.
static func append(data:Dictionary):
	var count:int=data.units.size()
	for i in count:
		var m:Dictionary=data.units[i].duplicate(true)
		var id:int=m.id
		var era:int=m.era
		m.sku=i+count
		m.nato=true
		m.name=NAMES[id][era]
		var arms:Array=ARMS[id]
		if era==0: arms=EARLY.get(id,arms)
		if era==2: arms=LATE.get(id,arms)
		if id==9 or id==12 or (id==3 and era>0) or (id==1 and era==0):
			var gun:Dictionary=data.units[i-id+1].weapons[0]
			if era==0:
				gun=data.units[i-id+19].weapons[1]
			m.weapons[0]=gun.duplicate(true)
			if id==9:
				m.weapons=[m.weapons[0],m.weapons[-1]]
				m.note="加强防护，机炮掩护步兵下车"
		if id==0:
			arms=arms.duplicate()
			arms[0]=m.name
			if era==1: arms[2]="M249"
		if id in [2,10,11]:
			m.reactive=0
			m.seats=4
			m.equipment=m.price-m.wage*m.seats
			m.armour[0]*=1.07
			m.armour[1]*=.95
		m.range=0.
		m.directRange=0.
		m.min_cost=INF
		for j in m.weapons.size():
			var w:Dictionary=m.weapons[j]
			w.name=arms[j]
			if not w.indirect and not w.get("air_only",false):
				w.accuracy=minf(.955,w.accuracy*1.04)
				w.cycle*=1.05
				m.directRange=maxf(m.directRange,w.range)
			elif w.indirect:
				m.spread*=.93
				w.cycle*=1.08
			if not w.anti_tank: m.min_cost=minf(m.min_cost,w.cost)
			m.range=maxf(m.range,w.range)
		if m.k==5:
			m.cargo=roundi(m.cargo*1.08)
			m.note="机动补给，载量 %d"%m.cargo
		data.units.append(m)
