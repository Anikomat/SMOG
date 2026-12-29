extends SceneTree
const Battle=preload("res://sim/battle.gd")
func _init():
	var args:=OS.get_cmdline_user_args()
	var b:=Battle.new(74219)
	if args.size()>0:
		var net=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
		if not b.install_bundle(net):
			quit(1)
			return
	b.pilot=[true,true]
	b.deployment[0].log_actions=true
	var first:=-1
	var spotted:=-1
	for t in 1600:
		b.step()
		if spotted==-1 and b.living.any(func(u):return u.seen>=b.time): spotted=b.time
		if b.weapons.fired>0 and first<0: first=b.time
		if b.time%100==0 or b.time==first:
			var distance:=INF
			var moving:=0
			var stuck:=0
			var service:=0
			var seen:=0
			var afloat:=0
			var closest:=[]
			for u in b.living:
				if u.embarked(): continue
				seen+=int(u.seen>=b.time)
				if u.moving: moving+=1
				if u.state: service+=1
				if not u.moving and u.leg<u.goals.size() and u.retry>b.time: stuck+=1
				if u.aerial: continue
				for v in b.living:
					if v.team==u.team or v.embarked() or v.aerial: continue
					var d:float=u.pos.distance_to(v.pos)
					if d<distance:
						distance=d
						closest=[u.model.id,u.pos,v.model.id,v.pos,b.map.clear(u.pos,v.pos,true)]
			print("T",b.time," n ",b.living.size()," moving ",moving," retry ",stuck," support ",service," seen ",seen," first ",spotted," shots ",b.weapons.fired," gap ",roundi(distance)," pair ",closest)
		if b.time==600:
			for g in b.groups:
				var active:=0
				var idle:=0
				var here:=0
				for u in g.units:
					if u.embarked(): continue
					if u.moving: active+=1
					if u.retry>b.time: idle+=1
					if u.leg>=u.goals.size(): here+=1
				print("g",g.id," t",g.team," ",g.label," at ",Vector2i(g.center)," mode ",g.mode," objective ",g.objective," n ",g.units.size()," moving ",active," retry ",idle," here ",here)
		if first>0 and b.time>=maxi(680,first+50): break
	print("FIRST ",first," SIGHTED ",spotted," sec ",first*.2," last shots ",b.weapons.fired)
	quit(int(first<0))
