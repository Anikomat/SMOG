extends SceneTree
## Read only. Check the meshes the renderer actually uses, without loading
## the game UI, writing player settings or fetching external assets.
const Actors=preload("res://view/volume/actors.gd")
const Geometry=Actors.Geometry
const Air=Actors.Air
const Bomber=Actors.Bomber
const Street=preload("res://view/volume/street_furniture.gd")
const Streets=preload("res://view/volume/streets.gd")
const Rail=preload("res://view/volume/rail_models.gd")
const Sports=preload("res://view/volume/sports.gd")
const Playsets=preload("res://view/volume/playsets.gd")
const Builder=preload("res://view/volume/apartments.gd")
const Battle=preload("res://sim/battle.gd")
const Field=preload("res://view/field.gd")
const Maps=Battle.Maps
var checks:=0
var errors:=0
var verbose:="--measure" in OS.get_cmdline_user_args()

func check(condition:bool,label:String):
	checks+=1
	if condition: return
	errors+=1
	if errors<18: printerr("FAIL ",label)

func size(key:String) -> Vector3:
	if not Geometry.keys.has(key):
		check(false,"unknown model "+key)
		return Vector3.ZERO
	return Geometry.model(key).get_aabb().size

func actors():
	var vehicles:=0
	for era in 3:
		for id in Battle.Eras.COUNT:
			if id in [0,6,7,18]: continue
			var sku:=Battle.Eras.sku(id,era)
			var gen:=sku/21
			var body:="body"+str(id)
			var turret:=""
			if id>=19:
				var kind:=0 if id==19 else (1 if gen==1 else (3 if gen==2 else 2))
				body="aa"+str([0,1,1,2][kind])
				turret="aa"+str(3+kind)
			elif Actors.Geo.MOUNTS[id].w>=0:
				turret="gun%d_%d"%[id,gen]
				if not Geometry.keys.has(turret): turret="gun%d_0"%id
			var hull:=size(body)
			var name:String=Battle.Eras.NAMES[id][era]
			check(hull.x>=5. and hull.x<11. and hull.z>=2.3 and hull.z<=4. and hull.y>=1.5 and hull.y<=3.4,name)
			if turret:
				var upper:=size(turret)
				check(upper.is_finite() and upper.z<4. and upper.y<4.,name+" turret")
			for wheel in range(1,4):
				check(absf(size(body+"_"+str(wheel)).x-hull.x)<.22,name+" wheels")
			vehicles+=1
			if verbose: print("BODY ",name," ",hull," ",turret)
	for kit in 5:
		for pose in preload("res://view/rhythm.gd").PHASES:
			var s:=size("man%d_%d"%[kit,pose])
			check(s.y>.20 and s.y<2.45,"infantry %d/%d"%[kit,pose])
			if pose>=37: check(s.y<.84 and s.x>2.,"prone silhouette %d/%d"%[kit,pose])
	check(absf(size("man0_0").y-1.764)<.02,"standing height")
	for i in 6:
		var wreck:=size("civil"+str(i))
		check(wreck.x>3.5 and wreck.x<9.5 and wreck.z<3.8,"road wreck "+str(i))
	print("GROUND variants ",vehicles," poses 200 road wrecks 6")

func aircraft():
	for fixed in [false,true]:
		var floor_px:float=(1.12 if fixed else 1.19)*Field.MODEL_SCALE
		check(is_equal_approx(Air.pixels_per_metre(.1,fixed,Field.MODEL_SCALE),floor_px),"overview minimum")
		for z:float in [2.,5.,9.,13.,19.,Field.MAX_ZOOM]:
			var px:=Air.pixels_per_metre(z,fixed,Field.MODEL_SCALE)
			check(is_equal_approx(px/z,Field.METRE),"air and ground scale at "+str(z))
			check(Air.aircraft_bounds(z).position.x<=-17.*px,"wingtip culling")
	var rotor:=size("heli")
	check(rotor.x>18. and rotor.x<21. and rotor.z>15. and rotor.z<17.,"rotor diameter")
	for era in 3:
		for role in 4:
			var jet:=Bomber.new().build(era).get_aabb().size if role==3 else size(Bomber.key(era,role))
			check(jet.x>15. and jet.x<=32. and jet.z>10. and jet.z<=31.,"airframe %d/%d"%[era,role])
			if verbose: print("AIR ",Bomber.C.JET_NAMES[era][role]," ",jet)

func equipment():
	for i in Streets.MODEL_COUNT:
		var s:=Street.new().make(i).get_aabb().size
		check(s.is_finite() and s.y>.02 and s.y<30.,"street "+str(i))
		if i in [0,1]: check(s.y>8. and s.y<9.,"streetlight")
		if verbose: print("FURNITURE ",i," ",s)
	for i in 8:
		var s:=Playsets.new().make_court(i).get_aabb().size
		check(s.is_finite() and s.y<6.,"courtyard "+str(i))
	for kind in [Rail.Kind.GONDOLA,Rail.Kind.VAN,Rail.Kind.TANK,Rail.Kind.FLAT,Rail.Kind.SHUNTER]:
		var key:=Rail.ensure(kind,true)
		var points:PackedVector3Array=Geometry.models[key].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var axles:={}
		for p in points:
			if absf(p.y)>.001: continue
			check(absf(absf(p.z)-.795)<.117,"rail contact "+key)
			axles[Vector2i(roundi(p.x*100.),signi(roundi(p.z)))]=true
		check(axles.size()==8,"wheel count "+key)
	var unit:=Field.METRE/Battle.Terrain.FIELD_SCALE
	for near in [false,true]:
		var key:=Sports.ensure_pitch(near,unit)
		var points:PackedVector3Array=Geometry.models[key].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var highest:=0.
		for p in points:
			if absf(p.x-12.)<.1 and absf(p.z)<1.7: highest=maxf(highest,p.y)
		check(absf(highest/unit-2.)<.15,"court goal height")

func survey(map_name:String):
	var b:=Battle.new(552,Maps.load_map(Maps.folder(map_name),true,false))
	var props:=b.environment.props
	var measured:={}
	var trees:=0
	var extent:=Vector2(INF,0.)
	for i in props.kind.size():
		var kind:=props.kind[i]
		if kind not in [props.TREE,props.SERVICE]: continue
		var index:=kind*32+props.style[i]
		if not measured.has(index): measured[index]=size("near%d_%d_0"%[kind,props.style[i]])
		var dims:=props.sizes[i]
		var s:Vector3=measured[index]*Vector3(dims.x*Actors.SQ,dims.z*Actors.LIFT,dims.y*Actors.SQ)/Field.METRE
		if kind==props.TREE:
			extent.x=minf(extent.x,s.y)
			extent.y=maxf(extent.y,s.y)
			trees+=1
		check(s.is_finite() and s.y>1. and s.y<40.,"object on "+map_name)
	print("SURVEY ",map_name," trees ",trees," height range ",extent)

func _init():
	Geometry.open()
	actors()
	aircraft()
	equipment()
	for key in ["moscow","freight","plains","four_lakes"]: survey(key)
	print("WORLD SCALE checks ",checks," failures ",errors)
	quit(int(errors>0))
