extends SceneTree
const Main=preload("res://view/main.gd")
const Drill=preload("res://tests/fixtures/approach.gd")

func _init():
	quit(int(not study()))

func study() -> bool:
	var b:=Main.Battle.new(74219)
	Drill.setup(b,0)
	var guarded:=0
	var handoffs:=0
	var volleys:=0
	var aided:=0
	var fired:=0
	var sheltered:=0
	var watches:={}
	var moments:=[]
	for i in 245:
		b.step()
		var squads:=0
		var persons:=0
		var who:=[]
		for u in b.groups[0].units:
			if u.covering_ally>=0:
				aided+=1
				for shot in b.weapons.shots:
					if shot.size()>10 and shot[10]==8*u.id:
						fired+=1
						moments.append([b.time,u.id,Vector2i(u.pos)])
			var m=u.people
			if not m.foot: continue
			var walking:=0
			var cover:=0
			var shots:=0
			for j in m.health.size():
				if m.health[j]<=0: continue
				var step:bool=m.pos[j].distance_squared_to(m.prev[j])>.01
				walking+=int(step)
				cover+=int(not step and m.guard[j]>b.time)
				shots+=int(not step and m.last_shot[j]==b.time)
				if b.map.tiles[b.map.index(m.pos[j])] in [2,3]: sheltered+=1
			if walking and cover:
				guarded+=1
				squads+=1
				persons+=cover
				if watches.has(u.id) and not (watches[u.id]&m.watch): handoffs+=1
				watches[u.id]=m.watch
			if walking and shots:
				volleys+=1
				who.append(u.id)
		if b.time%25==0:
			print("t ",b.time," anchor ",Vector2i(b.groups[0].center)," living ",b.living.size()," relay ",squads,"/",persons," moving with fire ",who," C ",b.owner[2])
	print("Vehicle support volleys ",moments)
	print("COVER ",guarded," handoffs ",handoffs," volleys ",volleys," supporting ",aided," vehicle fire ",fired," cover ",sheltered," ",b.tactics.approach.audit())
	return guarded>0 and volleys>0 and handoffs>0 and fired>0 and b.tactics.approach.bends>0
