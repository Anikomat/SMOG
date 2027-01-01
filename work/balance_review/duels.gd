extends SceneTree
## Isolated centre objective, one fixed budget per side, no off-map fire or refills.
const B=preload("res://sim/battle.gd")
const Commands=preload("res://sim/player_commands.gd")
const F=preload("res://sim/formation_policy.gd")
# [package, era, copies, groups]
const DUELS=[
	[[4,1,2,2],[4,1,2,1]],
	[[4,0,2,2],[4,2,1,1]],
	[[12,1,1,1],[7,2,1,1]],
	[[4,1,1,1],[3,1,1,1]]
]

func run_duel(index:int,layout:int,run_seed:int,swap:int):
	var cfg=preload("res://tests/arenas.gd").arena(run_seed,layout)
	cfg.points=[[192,192,-1]]
	if layout==0: cfg.grid.fill(0)
	var b=B.new(run_seed,cfg)
	b.configure_versus(false)
	b.income=0.
	var orders:=[]
	var defend:="--defend" in OS.get_cmdline_user_args()
	for s in 2:
		var setup:Array=DUELS[index][s^swap]
		var ids=F.pack(b.data,setup[0],setup[1])
		var groups:=[s]
		if setup[3]==2:
			Commands.apply(b,["new",1],s)
			groups.append(b.groups.size()-1)
		for i in setup[2]:
			Commands.apply(b,["buy",groups[i%groups.size()],ids],s)
		for id in groups: Commands.apply(b,["replenish",id,false],s)
		orders.append(["order",groups,b.ADVANCE,PackedVector2Array([Vector2(192,128),Vector2(192,256)])])
	var first:=[-1,-1]
	if "--delay" in OS.get_cmdline_user_args():
		for t in 50: b.step()
	if defend:
		Commands.apply(b,orders[1-swap],1-swap)
		for t in 75: b.step()
		Commands.apply(b,orders[swap],swap)
	else:
		for side in 2: Commands.apply(b,orders[side],side)
	for t in 600:
		b.step()
		for s in 2:
			if first[s]<0 and b.presence[0]&(1<<s): first[s]=b.time/5
	var rem:=[0.,0.]
	for u in b.living: rem[u.team]+=u.model.price*u.hp/u.model.hp
	for g in b.groups:
		for u in g.parked: rem[g.team]+=u.model.price*u.hp/u.model.hp
	var costs=b.land_paid.duplicate()
	var points=b.scores.duplicate()
	if swap:
		for pair in [costs,points,first,rem]: pair.reverse()
	print("DUEL ",JSON.stringify([index,layout,run_seed,swap,costs,points,first,rem]))

func _init():
	for i in (1 if "--delay" in OS.get_cmdline_user_args() else DUELS.size()):
		if "--defend" in OS.get_cmdline_user_args() and i<2: continue
		for layout in [0,1]:
			for run_seed in [1301,1302,1303,1304]:
				for flip in 2: run_duel(i,layout,run_seed,flip)
	quit()
