extends SceneTree
## Prepared position. Defenders start dismounted on a short line across the flag.
const B=preload("res://sim/battle.gd")
const F=preload("res://sim/formation_policy.gd")
const Commands=preload("res://sim/player_commands.gd")

func trial(wood:int,run_seed:int,flip:int):
	var grid:=PackedByteArray()
	grid.resize(120*120)
	var heights:=PackedInt32Array()
	heights.resize(grid.size())
	if wood:
		for y in range(48,72):
			for x in range(59,61): grid[y*120+x]=2
	var cfg:={"extent":960,"grid":grid,"elevation":heights,"points":[[480,480,-1]],
		"entries":[[[0,96],[0,480],[0,864]],[[960,96],[960,480],[960,864]]]}
	var b=B.new(run_seed,cfg)
	b.configure_versus(false)
	b.income=0.
	var g=b.groups[1-flip]
	g.center=Vector2(480,480)
	g.roster=F.pack(b.data,12,1) if "--mirror" in OS.get_cmdline_user_args() else F.pack(b.data,7,2)
	g.size=10
	for i in 10: b.spawn(g,g.roster[i],g.center+Vector2(0,(i-4.5)*12))
	b.issue(g,b.HOLD,PackedVector2Array([g.center]))
	Commands.apply(b,["buy",flip,F.pack(b.data,12,1)],flip)
	Commands.apply(b,["order",[flip],b.ADVANCE,PackedVector2Array([Vector2(480,416),Vector2(480,544)])],flip)
	for group in b.groups: group.replenish=false
	var first_take:=-1
	for i in 900:
		b.step()
		if b.owner[0]==flip and first_take<0: first_take=b.time/5
	print("POSITION ",JSON.stringify([wood,run_seed,flip,first_take,b.owner[0]==flip,b.owner[0]==1-flip,b.scores[flip],b.scores[1-flip]]))

func _init():
	for wood in 2:
		for run_seed in [1301,1302,1303,1304]:
			for flip in 2: trial(wood,run_seed,flip)
	quit()
