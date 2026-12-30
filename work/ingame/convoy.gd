extends SceneTree
# Diagnostic for long travel and actual infantry movement.
const B=preload("res://sim/battle.gd")
func _init():
	var args:=OS.get_cmdline_user_args()
	var b:=B.new(190382,B.Maps.load_map(B.Maps.folder(args[0] if not args.is_empty() else "basin"),true,false))
	b.pilot=[true,true]
	b.deployment[0].formation.record=true
	var ride:=[0,0,0,0,0,0,0,0]
	var first:=-1
	var ten:=-1
	var walk:={}
	for i in int(args[1] if args.size()>1 else 1000):
		b.step()
		if first<0 and b.weapons.fired: first=b.time
		if ten<0 and b.weapons.fired>10: ten=b.time
		var edge:=[0.,0.]
		var now:=[0,0,0,0,0,0,0,0]
		for u in b.living:
			var g=b.groups[u.group]
			edge[u.team]=maxf(edge[u.team],absf(g.entry.x-u.pos.x))
			if not u.people.foot or u.state: continue
			var k:=0
			if u.staging: k=1
			elif u.boarding: k=2
			elif u.embarked(): k=3
			elif u.leg>=u.goals.size() or u.pos.distance_to(u.goals[-1])<78.: k=4
			elif b.transport.threatened(b,u) or u.remount_after>b.time: k=5
			elif u.moving:
				k=6
				var strg=str(g.id,'/',g.mode)
				walk[strg]=walk.get(strg,0)+1
			else: k=7
			ride[k]+=1
			now[k]+=1
		if b.time%100==0 or b.time==25:
			print(b.time," edge ",Vector2i(edge[0],edge[1])," shots ",b.weapons.fired," foot ",now," lifts ",b.transport.pickups," drops ",b.transport.drops," kits ",b.deployment[0].formation.picks)
	print("first ",first," volley ",ten," ticks ",ride," walks ",walk)
	quit()
