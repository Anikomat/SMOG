extends RefCounted
# Optional local exercise. Normal scenarios still start with empty rosters.
const C=preload("res://sim/air_catalog.gd")
const Era=preload("res://sim/eras.gd")
# Keep the exercise aligned with the original camera framing.
const SHIFT:=Vector2(-45.,-25.)
const FOCUS:=Vector2(796.,778.)+SHIFT
# Global support engages immediately. Show the opening SAM launch, too.
const START_TICK:=30

static func setup(b,warmup:=START_TICK,offset:=SHIFT):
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
		# Both launchers start on the inner flank. Leave time for a new
		# stationary lock after the player unpauses the exercise.
		for row in [[20,0,-220,726],[19,2,-202,881],[5,1,-372,799]]:
			var slot:=Era.sku(row[0],row[1])
			support.roster.append(slot)
			b.spawn(support,slot,offset+Vector2(800+sign_t*row[2],row[3]))
		# Air crews pay the same price, use the same alert and runway queues
		# and must enter from the real edge, including in this scenario.
		for kind in [C.STRIKER,C.FIGHTER,C.INTERCEPTOR]:
			var id:int=b.air.buy(b,t,kind,true,[1,0,2][kind])
			b.air.assign(b,t,id,[C.CAP,C.INTERCEPT,C.CAS][kind])
	for tick in warmup: b.step()
	b.pilot[1]=true
