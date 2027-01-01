extends "res://tests/moscow_ui.gd"
## Fixed camera, weather and vehicle references. Exercise the production
## ground shader including page transitions, distant view and city blocks.
func run():
	set_field_viewport()
	spatial=not "--world2d" in OS.get_cmdline_user_args()
	var folder:=Maps.folder("moscow")
	game=Session.new(Maps.load_map(folder,spatial))
	root.add_child(f)
	f.setup(game.terrain,folder,game.scenery,spatial)
	var b:=game._battle
	var p:=b.environment.props
	for i in [652,679]:
		var axis:=Vector2.from_angle(p.yaw[i])
		var outside:=p.pos[i]-axis.orthogonal()*(p.sizes[i].y*.5+6.)
		# A tree hides the whole reference hull at the centre of the
		# market entrance. Park to the right, clear of the foot patrol.
		if i==652:
			b.spawn(b.groups[0],0,outside-axis*5.+axis.orthogonal()*2.)
			outside+=axis*10.
		var tank:=b.spawn(b.groups[0],2,outside)
		tank.heading=p.yaw[i]+(0. if i==652 else PI*.5)
		tank.turn_from=tank.heading
		tank.gun_yaw=tank.heading
		tank.gun_from=tank.heading
		print("REFERENCE ",i," center ",p.pos[i]," size ",p.sizes[i]," vehicle ",tank.pos)
	var angle:=-.76
	for i in 3:
		var truck:=b.spawn(b.groups[0],5,Vector2(1693.+i*5.,1508.-i*5.)*b.map.world_scale)
		truck.heading=angle
		truck.turn_from=angle
	state=game._snapshot(false)
	for row in [
		[p.pos[652],8.7,"market"],
		[p.pos[652]+Vector2.ONE*5.,22.5,"doors"],
		[p.pos[679]+Vector2.ONE*9.,19.5,"office"],
		[Vector2(1680,1520)*b.map.world_scale,14.,"crossing"],
		[Vector2(1560,1266)*b.map.world_scale,21.,"parking"],
		[Vector2(1680,1520)*b.map.world_scale,3.85,"district"],
		[Vector2(3036,371)*b.map.world_scale,17.,"tracks"],
		[Vector2(1680,1520)*b.map.world_scale,23.5,"kerb"]
	]:
		await show_at(row[0],row[1],"scale-"+row[2])
		check(f.scale_factor>0. and f.map.extent==5000,"world coordinates "+row[2])
		print("SCALE ",row[2]," camera ",f.center," zoom ",f.scale_factor)
	print("STREET SCALE checks ",checks," failures ",failures)
	quit(int(failures>0))
