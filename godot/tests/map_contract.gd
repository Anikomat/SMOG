extends SceneTree
const Maps=preload("res://sim/map_catalog.gd")
const Battle=preload("res://sim/battle.gd")
const Session=preload("res://sim/session.gd")
var failures:=0
var checks:=0
func check(ok:bool,why:String):
	checks+=1
	if ok:return
	failures+=1
	printerr("FAIL ",why)

func street_schema(data:Dictionary):
	var old:=data.duplicate()
	old.landscape=data.landscape.duplicate()
	old.landscape.erase("street")
	check(Maps.validate(old).is_empty(),"existing map without roadside data")
	var legacy:=Battle.new(731,old)
	check(legacy.environment.props.catalogue.street.is_empty(),"legacy scene has no roadside objects")
	var valid:=[[44,44,0.,0,0],[10.,11.,-PI,8,65535]]
	var sample:=data.duplicate()
	sample.landscape=old.landscape.duplicate()
	sample.landscape.street=valid
	check(Maps.validate(sample).is_empty(),"first and last roadside model")
	var current:=Battle.new(731,sample)
	check(current.environment.props.catalogue.street.size()==2,"both rows loaded")
	check(legacy.environment.props.pos==current.environment.props.pos and legacy.map.tiles==current.map.tiles,"no collision or target indices changed")
	check(legacy.rng.state==current.rng.state,"no simulation entropy consumed by props")
	for bad in [null,{},[0],[[1,1]],[[1,1,0,6]],[[1,1,0,0,8,0]],[[-1,2,.5,3,7]],[[data.extent+1,2,.5,3,7]],[[0,0,INF,1,0]],[[0,0,0,9,0]],[[0,0,0,1.1,0]],[[0,0,0,-1,0]],[[1,2,3.,5,-1]],[[1,2,3.,5,65536]],[[1,2,3.,5,"x"]]]:
		sample.landscape.street=bad
		check(not Maps.validate(sample).is_empty(),"invalid roadside row "+str(bad))
	var too_many:=[]
	too_many.resize(4097)
	too_many.fill(valid[0])
	sample.landscape.street=too_many
	check(not Maps.validate(sample).is_empty(),"reject unbounded map extras")

func _init():
	for row in Maps.presets:
		var path:=Maps.folder(row.id)
		var raw:=Maps.load_map(path)
		print(row.id," ",raw.get("error","OK"))
		check(not raw.has("error"),row.id)
		if raw.has("error"): continue
		var info:=Maps.preview(path,true)
		var b:=Battle.new(int(info.seed),raw)
		var display=Maps.Terrain.new({"extent":b.map.extent,"source_extent":b.map.source_extent,"display_source":b.map})
		display.load_surface(("res://assets" if path.is_empty() else path)+"/lod")
		check(display.surface!=null and display.ray_height==b.map.ray_height,"display elevation and pick bounds "+row.id)
		# A click on sloping ground must converge in projection even on
		# a ridge where multiple ground points project to the same pixel.
		var worst:=0.
		for i in 512:
			var sample:=Vector2(((i*383)%521)+1,((i*191)%523)+1)*(float(display.extent)/527.)
			var target:Vector2=display.project(sample)
			var hit:Vector2=display.unproject(target)
			if hit.x<=1. or hit.y<=1. or hit.x>=display.extent-1. or hit.y>=display.extent-1.: continue
			worst=maxf(worst,display.project(hit).distance_to(target))
		print("ground inverse ",row.id," error ",worst)
		check(worst<.001,"click inverse on slopes "+row.id)
		check(b.points.size()==info.points.size() and b.map.extent*2==info.km*1000 and b.victory_target==info.target,"match preview")
		for i in b.points.size():
			check(b.points[i].is_equal_approx(Vector2(info.points[i][0],info.points[i][1])*Maps.Terrain.FIELD_SCALE),"scale "+row.id)
			var holder:int=b.owner[i]
			for t in 2: check(b.scoring_point(t,i)==(holder!=t),"authored scoring")
		var routes:=[0,0]
		for side in 2:
			for entry in b.data.entries[side]:
				var start:=Vector2(entry[0],entry[1])
				check(b.map.tiles[b.map.index(start)]!=5,"dry entry")
				for point in b.points:
					if b.map.tiles[b.map.index(point)]!=5 and not b.map.land.get_id_path(b.map.anchor(start,false),b.map.anchor(point,false)).is_empty():
						routes[side]+=1
			check(routes[side]==3*b.points.size(),row.id+" route reachability "+str(routes[side]))
		print("routes ",routes," victory ",b.victory_target)
		var bad:=raw.duplicate()
		bad.grid=[0,1]
		check(not Maps.validate(bad).is_empty(),"reject truncated grid")
		bad=raw.duplicate()
		bad.points=[[9,2,0,{"id":"A","mask":1}],[10,5,1,{"id":"A"}]]
		check(not Maps.validate(bad).is_empty(),"reject duplicate")
		if raw.points.size()==3:
			b.time=25
			b.owner[0]=1
			b.scores[1]=599
			b.capture()
			check(b.winner==1,"short battle reachable target")
	var m:=Maps.load_map("")
	if not m.has("error"):
		street_schema(m)
		m.points=[[25,22,0,{"id":"K","mask":1}],[10,10,-1,{"id":"T","mask":2}]]
		m.points.reverse()
		var s:=Session.new(m)
		s.apply_options({"weather":"rain","hour":6.5,"rate":1.25,"opening":1200})
		var b:=s._battle
		check(b.point_ids[0]=="T" and b.scoring_point(1,0) and not b.scoring_point(0,0) and b.scoring_point(0,1),"by ID not array position")
		b.disable_point(1)
		b.time=25
		s._apply(["hour",23.])
		s._apply(["weather","clear"])
		s._apply(["rate",5.])
		b.capture()
		check(b.scores[0]==0 and b.point_masks[1]==0,"disabled")
		check(b.starting_cash==1200 and b.income==1.25 and s.start_weather=="rain" and b.environment.clock_hour==6.5,"setup locked")
		b.disable_point(0)
		check(b.deathmatch and b.winner<0 and is_zero_approx(b.income),"no usable points enters deathmatch")
		b.step()
		check(b.winner==2,"empty field settled on next tick")
	print("MAP CONTRACT ",checks," failures ",failures)
	quit(int(failures>0))
