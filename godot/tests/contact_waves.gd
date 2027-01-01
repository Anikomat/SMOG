extends SceneTree
# Equal, ordinary purchases and orders, no script-driven casualties.
# Mirrored by seed and side. Only the observed group's tempo changes.
const B=preload("res://sim/battle.gd")
const F=B.Deployment.Formation
const A=preload("res://tests/arenas.gd")
const TICKS:=1200
const KITS:=[0,2,4,6,8,10,12,16]
var failures:=0

func check(value:bool,why:String):
	if not value:
		failures+=1
		printerr("FAIL ",why)

func trial(layout:int,side:int,tempo:int) -> Dictionary:
	var key:=39752+layout
	var raw:=A.arena(key,layout%8)
	var b:=B.new(key,raw)
	b.set_starting_cash(2160)
	b.pilot=[false,false]
	var point:=b.points[1]
	var line:=PackedVector2Array([point-Vector2(0,47),point+Vector2(0,47)])
	var kit:int=KITS[(layout*3+layout/8)%KITS.size()]
	var ids:=F.pack(b.data,kit,1)
	for s in 2:
		var group=b.groups[s]
		group.tempo=tempo if s==side else B.Group.Tempo.TOGETHER
		check(b.buy(group,ids),"same purchase")
		b.issue(group,b.ADVANCE,line)
	var g=b.groups[side]
	var first:=-1
	var first_shot:=-1
	var holding:=0
	var contested:=0
	var fighters:=0
	var peak:=0
	var inside:=0
	var times:={}
	var leaves:={}
	var crossed:={}
	for tick in TICKS:
		b.step()
		var current:=0
		var firing:=0
		for u in g.units:
			if u.staging or u.state!=0 or u.hp<=0.: continue
			if not leaves.has(u.id):
				leaves[u.id]=b.time
				times[b.time]=times.get(b.time,0)+1
			if u.model.k>=4 or u.aerial or u.defence or u.embarked(): continue
			var d:float=u.pos.distance_to(point)
			if d<=b.ranges.point:
				if first<0: first=b.time
				if not crossed.has(u.id): crossed[u.id]=b.time
				current+=1
			if d<96. and u.last_shot>=b.time-49:
				firing+=1
				if first_shot<0: first_shot=b.time
		if b.owner[1]==side: holding+=1
		if b.presence[1]==3: contested+=1
		peak=maxi(peak,firing)
		fighters+=firing
		inside+=current
	var one:=0
	var together:=0
	for n in times.values():
		if n==1: one+=1
		else: together+=n
	var first_pack:=0
	for enter in crossed.values():
		if enter<=first+49: first_pack+=1
	check(g.roster==ids and g.size==F.SIZE and g.alive,"identity")
	check(g.spent>=b.replacements_paid[side] and b.money[side]>=0,"ledger")
	return {"seed":key,"tempo":tempo,"side":side,"kit":kit,"owned":holding,"disputed":contested,
		"contact":first_shot,"arrival":first,"first_pack":first_pack,"near":inside,"peak":peak,
		"fire":fighters,"loss":g.lost_value,"spent":g.spent,"rebuild":b.replacements_paid[side],
		"departures":leaves.size(),"solo":one,"together":together,"steps":b.time,"rides":b.transport.pickups[side]}

func _init():
	var args:=OS.get_cmdline_user_args()
	var layouts:=16 if "--full" in args else 2
	var path:=ProjectSettings.globalize_path("res://../work/ingame/local/tempo")
	DirAccess.make_dir_recursive_absolute(path)
	var out:=FileAccess.open(path.path_join("matches.jsonl" if layouts>2 else "quick.jsonl"),FileAccess.WRITE)
	if not out: quit(1);return
	for layout in layouts:
		for side in 2:
			for tempo in 3:
				var row:=trial(layout,side,tempo)
				out.store_line(JSON.stringify(row))
		out.flush()
	out.close()
	print("CONTACT WAVES matches ",layouts*6," ticks ",layouts*6*TICKS," failures ",failures)
	quit(int(failures>0))
