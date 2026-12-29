extends SceneTree
const Battle=preload("res://sim/battle.gd")
var station:=[]
# Optional local exercise. Normal scenarios still start with empty rosters.
const C=preload("res://sim/air_catalog.gd")
const Era=preload("res://sim/eras.gd")
# Keep both lines under one air-support assignment after the 4x4 split.
const SHIFT:=Vector2(-45.,-25.)
const FOCUS:=Vector2(796.,778.)+SHIFT
const START_TICK:=66

func setup(b,warmup:=START_TICK,offset:=SHIFT):
	b.pilot=[false,false]
	b.money=[2450.,2450.]
	for t in 2:
		var sign_t:=1 if t==0 else -1
		var g=b.groups[t]
		g.label="前沿混成群"
		var line:=[[2,0,-78,686],[2,1,-92,728],[2,2,-81,756],[1,0,-70,825],[7,1,-90,855],
			[11,1,-138,694],[0,2,-67,705],[6,0,-54,767],[0,1,-72,837],[8,1,-97,878],
			[12,1,-122,822],[3,0,-53,866],[18,1,-154,804],[19,1,-145,748],[5,1,-258,844]]
		g.size=line.size()
		for row in line:
			var slot:=Era.sku(row[0],row[1])
			g.roster.append(slot)
			b.spawn(g,slot,offset+Vector2(800.+sign_t*row[2],row[3]+t*9))
		b.issue(g,b.ADVANCE,PackedVector2Array([offset+Vector2(800+sign_t*22,676),offset+Vector2(800+sign_t*16,874)]))
		var support=b.create(t,"机动防空群",1)
		support.size=3
		for row in [[20,station[0],station[1],station[2]],[19,2,-202,881],[5,1,-372,799]]:
			var slot:=Era.sku(row[0],row[1])
			support.roster.append(slot)
			b.spawn(support,slot,offset+Vector2(800+sign_t*row[2],row[3]))
		# Air crews pay the same price, use the same alert and runway queues
		# and must enter from the real edge, including in this scenario.
		for kind in [C.STRIKER,C.FIGHTER,C.INTERCEPTOR]:
			var id:int=b.air.buy(b,t,kind,true,[1,0,2][kind])
			b.air.assign(b,t,id,[C.CAP,C.INTERCEPT,C.CAS][kind],b.air.region(FOCUS-SHIFT+offset))
	for tick in warmup: b.step()
	b.pilot[1]=true

func _init():
	for row in [[0,-230,742],[0,-246,726],[0,-238,765],[0,-220,726],[0,-248,792],[0,-205,755],[0,-265,734],[0,-238,700]]:
		var b:=Battle.new()
		station=row
		setup(b)
		var max_lock:=[0.,0.]
		var tracking:=[0,0]
		var waits:=[0,0]
		var sam:=[0,0]
		var prev:=[b.air.stats[0].sam,b.air.stats[1].sam]
		var signals:={}
		for k in 310:
			b.step()
			for team in 2:
				var s:Dictionary=b.air.stats[team]
				for name in ["gun","sam","interceptions","strikes","assist","lost","returned"]:
					if s[name] and not signals.has(name): signals[name]=b.time
				if s.sam>prev[team] and not sam[team]: sam[team]=b.time
			for u in b.living:
				if u.model.id!=20: continue
				max_lock[u.team]=maxf(max_lock[u.team],u.air_lock)
				if u.sight_tick==b.time: tracking[u.team]+=1
				if u.moving or u.slewing: waits[u.team]+=1
		print("AIR Case ",row," early ",prev," SAM ",sam," events ",signals)
	quit()
