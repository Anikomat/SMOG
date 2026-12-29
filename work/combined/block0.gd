extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Main=preload("res://view/main.gd")

func _init():
	var args:=OS.get_cmdline_user_args()
	var n:=int(args[0]) if args.size() else 5
	var start:=int(args[1]) if args.size()>1 else 0
	var count:=int(args[2]) if args.size()>2 else 4
	var first:=int(args[3]) if args.size()>3 else 0
	var seednum:=int(args[4]) if args.size()>4 else 198
	var boarded:=0
	var housed:=0
	var trials:=0
	for map_id in range(start,start+count):
		var terrain={}
		if map_id:
			var root_dir:=Main.winter_folder(map_id-1)
			terrain=JSON.parse_string(FileAccess.get_file_as_string(root_dir+"/map.json"))
		for i in range(first,first+n):
			var b:=Battle.new(seednum+i*67+map_id,terrain.duplicate(true))
			b.pilot=[false,false]
			b.air.auto_enabled=false
			b.map.budget=96
			var props=b.environment.props
			var candidates:=[]
			for id in props.kind.size():
				if props.kind[id]==props.HOUSE and b.quarters.suitable(b,id) and b.quarters.destination(b,props.pos[id])==id:
					candidates.append(id)
			if candidates.is_empty():
				print("no houses ",map_id)
				break
			var id:int=candidates[(i*117+seednum)%candidates.size()]
			var at:Vector2=props.pos[id]
			var src:=Vector2.INF
			var start_car:=Vector2.INF
			var dest:Vector2=at
			var route:PackedVector2Array
			for j in 26:
				var dir:=Vector2.from_angle(i*1.251+j*.58)
				var p:=at+dir*110.
				var q:=p+dir.rotated(1.)*5.
				if p!=p.clampf(12.,b.map.extent-12.): continue
				if not b.map.passable(p,q,false,1.1): continue
				if not b.map.passable(p+dir.orthogonal()*3.,p-dir.orthogonal()*3.,false): continue
				var r:=b.map.safe_point(at-dir*7.,false)
				b.map.budget=64
				route=b.map.route(p,r,false,.12)
				if route.is_empty(): continue
				src=p
				start_car=q
				break
			if not src.is_finite(): print("no origin ",map_id," ",i);continue
			var team:=0 if at.x<b.map.extent*.5 else 1
			var g=b.groups[team]
			g.roster=[7,[1,8,9][i%3]]
			g.size=2
			var u=b.spawn(g,g.roster[0],src)
			var car=b.spawn(g,g.roster[1],start_car)
			b.issue(g,b.MOVE,PackedVector2Array([dest]))
			var entered:=-1
			var exited:=-1
			var mounted:=-1
			var walking:=-1
			var other:=-1
			var trace:=""
			for k in 490:
				b.step()
				if u.embarked() and mounted<0: mounted=b.time
				if not u.embarked() and mounted>=0 and walking<0: walking=b.time
				if u.garrison>=0:
					if u.garrison==id:
						entered=b.time
						break
					else: other=u.garrison
				if k%50==49:
					trace+=" |%d d%d at%d aim%d g%d %d/%d"%[b.time,round(u.pos.distance_to(at)),u.garrison,u.house_goal,g.shelter_id,u.leg,u.goals.size()]
				if b.winner>=0 or u.hp<=0.: break
			if entered>0:
				b.issue(g,b.MOVE,PackedVector2Array([src]))
				for k in 230:
					b.step()
					if u.garrison<0 and u.pos.distance_to(at)>10.:
						exited=b.time
						break
			trials+=1
			boarded+=int(mounted>0)
			housed+=int(entered>0 and exited>entered)
			print("RUN ",map_id,"/",i," bld ",id," success ",int(entered>0 and exited>entered)," picked ",mounted," left ",walking," inside ",entered," out ",exited," other ",other)
			if entered<0 or exited<0:
				for v in [u,car]:
					if not v.goals: continue
					var s=b.map.structures
					var dest0=v.goals[-1]
					b.map.budget=64
					print("ID ",v.model.id," gate ",v.house_gate," sd ",dest0," swim ",v.swim," clearance ",v.clearance," retry ",v.retry," shunt ",v.shunt_left," heading ",v.heading," route ",v.route," way ",v.waypoint," safe1 ",b.map.passable(v.pos,v.pos,v.swim,v.clearance)," safe2 ",b.map.passable(dest0,dest0,v.swim,v.clearance))
					var chain=b.map.hex_route(v.pos,dest0,v.swim)
					var head=v.pos
					for p in chain:
						var dest1=b.map.safe_point(p,v.swim,v.clearance)
						var hit=s.first(head,dest1,v.clearance)
						var bypass=s.detour(b.map,head,dest1,v.swim,v.clearance)
						print("NEXT ",head," -> ",dest1," hit ",hit," detour ",bypass)
						head=dest1
						if hit.y<0: continue
						var r=s.boxes[int(hit.y)]
						var end=s.next_exit(b.map,v.pos,dest1,v.swim,v.clearance,r)
						print("END ",end," block ",r," ids ",s.nearby(r.get_center(),22.))
					for dx in 6:
						var dp=dest0.move_toward(v.pos,(dx+1)*4.)
						print("alt ",dx," ",dp," route ",b.map.route(v.pos,dp,v.swim,v.clearance))
				print("  ",src," -> ",at," gate ",u.house_gate," u ",u.pos," dest ",u.goals," carrier ",car.pos," hp ",u.hp," crew ",u.people.pos," ",trace)
	print("TOTAL ",trials," rides ",boarded," houses ",housed)
	quit(0)
