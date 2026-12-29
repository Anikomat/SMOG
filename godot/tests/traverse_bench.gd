extends SceneTree
# Compare whole simulated ticks at a repeatable density. Tick time changes
# with survival, so print population and active contacts with the timing.
const Battle=preload("res://sim/battle.gd")
const Field=preload("res://tests/fixtures/battlefield.gd")

func _init():
	var config:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(Field.folder()+"/map.json"))
	for pass_id in 2:
		var b:=Battle.new(74219,config)
		Field.setup(b)
		for k in 16:
			var g=b.create(k%2,"test",0)
			g.size=20
			var signx:=1 if k%2==0 else -1
			var y:=382.+(k/2)*34.
			for j in 20:
				var site:=Vector2(504.-signx*(68+(j%5)*9),y+6*(j/5))
				var m:int=b.data.formations[(k/2)%9].kinds[j]
				g.roster.append(m)
				b.spawn(g,m,b.map.dry(site))
			g.replenish=false
			b.issue(g,b.ADVANCE,PackedVector2Array([Vector2(504+signx*62,y-11.),Vector2(504+signx*62,y+21.)]))
		var frames:=[]
		var combat:=[]
		var tested:=0
		var pop:=0
		var shots:=0
		for t in 110:
			var start:=Time.get_ticks_usec()
			b.step()
			if t<10: continue
			frames.append((Time.get_ticks_usec()-start)*.001)
			combat.append(b.timings[2]*.001)
			tested+=b.weapons.tested
			pop+=b.living.size()
			shots+=b.weapons.shots.size()
		frames.sort()
		combat.sort()
		print("TRAVERSE PERF ",pass_id," 100 ticks ms median ",frames[50]," p95 ",frames[95]," combat ms median ",combat[50]," p95 ",combat[95]," pop ",pop*.01," pairs ",tested," shots ",shots," hp ",b.living[0].hp)
	quit()
