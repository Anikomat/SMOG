extends RefCounted

# Air defence and the helicopter are ordinary group slots. Their armour
# class stays compatible with the six inputs of the land policy.
const Pace=preload("res://sim/pace.gd")
const Ballistics=preload("res://sim/ballistics.gd")
const BASE:=18
const HIND:=18
const GUN:=19
const SAM:=20
const FIGHTER:=0
const INTERCEPTOR:=1
const STRIKER:=2
const BOMBER:=3
enum { NONE, CAP, INTERCEPT, CAS, CARPET }
const RACK:=8
const PATTERN:=Vector2(RACK,4)*32.
# Reserve the original nine card IDs for existing exercises and UI bindings.
const SIDE_CARDS:=12
const CARD_COUNT:=SIDE_CARDS*2
static func card(kind:int,era:int,nato:=false) -> int:
	return (SIDE_CARDS if nato else 0)+(9+era if kind==BOMBER else era*3+kind)

static func card_kind(id:int) -> int:
	return BOMBER if id%SIDE_CARDS>=9 else id%3

static func card_era(id:int) -> int:
	id%=SIDE_CARDS
	return id-9 if id>=9 else id/3

static func footprint(point:Vector2,extent:float) -> Rect2:
	var span:=PATTERN.min(Vector2.ONE*(extent-2.))
	return Rect2((point-span*.5).clamp(Vector2.ONE,Vector2.ONE*(extent-1.)-span),span)

static func drop_point(area:Rect2,lane:int,column:int) -> Vector2:
	return area.position+area.size*Vector2((column+.5)/RACK,(lane+.5)/FORMATION)

const TASKS:=["待命","制空","拦截","近地支援","地毯轰炸"]
const GROUND:=[HIND,GUN,SAM]
const JETS:=[
	{"name":"MiG-29","role":"战斗机","price":520,"tasks":[CAP,INTERCEPT],"hp":76.,"fuel":172.,"ordnance":4,"turn":68.,"speed":245.,"dash":325.,"alt":5200.,"sensor":680.,"reach":430.,"service":27.,"note":"巡逻制空，也可待命拦截"},
	{"name":"MiG-31","role":"截击机","price":620,"tasks":[INTERCEPT],"hp":89.,"fuel":154.,"ordnance":4,"turn":59.,"speed":270.,"dash":410.,"alt":6800.,"sensor":910.,"reach":590.,"service":35.,"note":"雷达引导，高速迎击来袭目标"},
	{"name":"Su-25","role":"攻击机","price":420,"tasks":[CAS],"hp":105.,"fuel":166.,"ordnance":2,"turn":58.,"speed":195.,"dash":245.,"alt":2240.,"sensor":270.,"reach":214.,"service":31.,"note":"防空优先，导弹连射与炸弹连投"},
	{"name":"Tu-22M2","role":"轰炸机","price":960,"tasks":[CARPET],"hp":150.,"fuel":210.,"ordnance":RACK,"turn":45.,"speed":230.,"dash":290.,"alt":3100.,"sensor":220.,"reach":0.,"service":56.,"note":"四机平行投弹，覆盖指定区域，可能误伤友军"}
]
# Sensor radius is horizontal, weapon limits use slant range. All three
# distances are authored in tens of metres. Ceiling is already in metres.
const DEFENCE:={
	GUN:{"sensor":296.,"range":202.,"min":3.,"ceiling":1620.,"slope":5.7,"mps":867.,"acquire":.65,"damage":19.,"cycle":1.20},
	SAM:{"sensor":545.,"range":416.,"min":46.,"ceiling":4400.,"slope":11.5,"mps":633.,"acquire":2.25,"damage":81.,"cycle":5.4}
}
# Table speeds are true airspeed in m/s. Heading, timers and travel share battle seconds.
const AIR_TIME:=Pace.TRAVEL_SECONDS
const FLIGHT_RATE:=1.
const TABLE_UNIT:=10./Pace.METRES
const LOOKAHEAD:=5.5/FLIGHT_RATE
const SUBSTEPS:=4
const HIND_KMH:=[260.,270.,270.]
const FORMATION:=4
const REPLACE_DELAY:=20
const REPLACE_RATE:=.80

static func spare(model:Dictionary) -> int:
	return ceili(model.price*REPLACE_RATE/FORMATION)

# A dedicated secondary weapon on one living rifleman. It has a separate
# inventory rather than overloading the four ground-fire weapon slots.
static func shoulder(era:int) -> Dictionary:
	return {"name":["Strela-2","Igla-1","Igla"][era],
		"sensor":[149.,187.,216.][era]*TABLE_UNIT,"range":[132.,167.,196.][era]*TABLE_UNIT,
		"min":12.*TABLE_UNIT,"ceiling":[930.,1320.,1570.][era],"mps":483.,
		"acquire":[.90,.66,.47][era],"chance":[.46,.56,.64][era],"rounds":1,"damage":48.,"reload_ticks":30}
# Air-to-ground identification range, distinct from the air-search radar.
# Fighters fly higher, while the strike crew uses a wider ground scan.
const GROUND_SIGHT:=[226.,182.,290.,128.]
const MAX_ATTACKS:=2
# The release envelope still belongs to the weapon. The lower run-in
# level leaves time to settle the sight before passing the target.
const STRIKE_RUN:=1240.
const RELEASE_LIMIT:=1620.

static func weapon(title:String,kind:String,distance:float,damage:float,cycle:float,accuracy:float,minimum:float,trace:Array,sky:=false) -> Dictionary:
	return {"name":title,"kind":kind,"range":distance*TABLE_UNIT,"min":minimum*TABLE_UNIT,"accuracy":accuracy,"moving":.68,
		"damage":damage,"cycle":cycle,"indirect":false,"vs":Ballistics.MATCHUPS[kind],
		"cost":Ballistics.COST[kind],"anti_tank":kind=="missile","air_only":sky,"trace":trace}

static func register(data:Dictionary):
	var entries:=[
		[HIND,"Mi-24P","武直",148,88.,Pace.from_kmh(HIND_KMH[1]),174,2,7,4,"低空伴随，机炮与反装甲导弹",[
			weapon("GSh-30K 机炮","auto",178.,15.,1.65,.76,0.,[4,.076,.2]),
			weapon("9M114 导弹","missile",305.,27.,6.2,.73,32.,[1,0.,.67])]],
		[GUN,"ZSU-23-4","自行高炮",68,93.,7.8,115,4,4,0,"伴随近防，低空优先，短停自卫",[
			weapon("四联 23mm 高炮","auto",202.,19.,1.2,.7,3.,[7,.054,.15],true),
			weapon("23mm 自卫","auto",89.,8.,2.3,.53,0.,[4,.067,.15])]],
		[SAM,"9K33","防空导弹",118,84.,8.1,99,5,5,6,"驻停搜索和发射，近距有盲区",[
			weapon("9M33 防空导弹","missile",416.,81.,5.4,.72,46.,[1,0.,1.],true)]]]
	for e in entries:
		var m:Dictionary=data.units[1].duplicate(true)
		m.merge({"id":e[0],"name":e[1],"role":e[2],"price":e[3],"hp":e[4],"speed":e[5],"sight":e[6],
			"seats":e[7],"wage":e[8],"equipment":e[3]-e[7]*e[8],"at_capacity":e[9],"note":e[10],
			"weapons":e[11],"protection":3 if e[0]==HIND else 1,
			"min_cost":3. if e[0]!=SAM else INF,"range":0.,"directRange":0.,"kits":[]},true)
		if m.id==HIND: m.cruise_kmh=HIND_KMH
		for w in m.weapons:
			m.range=maxf(m.range,w.range)
			if not w.air_only: m.directRange=maxf(m.directRange,w.range)
		data.units.append(m)

static func air_to_air(task:int) -> bool:
	return task==CAP or task==INTERCEPT

static func is_inside(p:Vector2,extent:float) -> bool:
	return p.x>=0. and p.x<=extent and p.y>=0. and p.y<=extent

const NATO_JETS:=[["F-4E","F-14A","A-7D","B-52G"],["F-16C","F-15C","A-10A","B-1B"],["F-16CJ","F-14D","F-15E","B-2A"]]
const JET_NAMES:=[["MiG-23M","MiG-25P","Su-17M2","Tu-16"],["MiG-29","MiG-31","Su-25","Tu-22M2"],["MiG-29S","MiG-31B","Su-25T","Tu-22M3"]]
# Interceptors count individual shots. Attackers count release groups;
# both the bomb rack and the missile rail have their own finite stores.
const LOADS:=[[2,3,2,RACK],[4,4,2,RACK],[6,6,2,RACK]]
static func jet(kind:int,era:int,nato:=false) -> Dictionary:
	var model:Dictionary=JETS[kind].duplicate(true)
	model.nato=nato
	model.name=(NATO_JETS if nato else JET_NAMES)[era][kind]
	model.era=era
	model.ordnance=LOADS[era][kind]
	model.missiles=0 if kind==BOMBER else (2 if kind==STRIKER else model.ordnance)
	model.bombs=RACK if kind==BOMBER else (2 if kind==STRIKER else 0)
	model.flares=[2,3,4][era]
	model.price=FORMATION*roundi(model.price/float(FORMATION)*[.66,1.,1.54][era])
	model.hp*= [.87,1.,1.09][era]*Pace.UNIT_HP
	model.sensor*= TABLE_UNIT*[.71,1.,1.32][era]
	model.ground_sight=GROUND_SIGHT[kind]*TABLE_UNIT*[.80,1.,1.18][era]
	model.reach*= TABLE_UNIT*[.73,1.,1.27][era]
	model.fuel*= [.91,1.,1.08][era]
	model.turn+= [-5.,0.,2.][era]
	model.acquire= [.35,0.,-.21][era]
	model.guidance= [-.125,0.,.075][era]
	model.countermeasures= [0.,.075,.16][era]
	model.scatter= [1.72,1.,.68][era]
	model.service*= [.91,1.,1.13][era]
	if nato:
		model.sensor*=1.06
		model.service*=1.07
		model.fuel*=.97
	return model

static func update_defence(data:Dictionary):
	for m in data.units:
		if m.k==0:
			m.manpads=shoulder(m.era)
			if m.nato: m.manpads.name=["Redeye","Stinger","FIM-92C"][m.era]
			m.note+="，配多地形车接送与补员"
		if m.id not in [GUN,SAM]: continue
		var cfg:Dictionary=DEFENCE[m.id].duplicate()
		var e:int=m.era
		cfg.sensor*= TABLE_UNIT*[.71,1.,1.31][e]
		cfg.range*= TABLE_UNIT*[.77,1.,1.23][e]
		cfg.min*= TABLE_UNIT*[1.18,1.,.72][e]
		cfg.ceiling*= [.9,1.,1.16][e]
		# A flat-terrain ceiling must fit inside both the slant sphere and
		# the elevation limit. Round down to a whole metre. Terrain and
		# line of sight can still make lower targets unreachable.
		var slope:float=cfg.slope
		cfg.ceiling=floorf(minf(cfg.ceiling,Pace.metres(cfg.range)*slope/sqrt(1.+slope*slope)))
		cfg.acquire*= [1.45,1.,.62][e]
		cfg.cycle*= [1.19,1.,.84][e]
		cfg.damage*= [.9,1.,1.12][e]
		cfg.guidance=[-.12,0.,.085][e]
		m.aa=cfg
		m.range=cfg.range
		m.weapons[0].range=cfg.range
		m.weapons[0].min=cfg.min
		m.weapons[0].damage=cfg.damage
		m.weapons[0].cycle=cfg.cycle
