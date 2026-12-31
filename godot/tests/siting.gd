extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Field=preload("res://view/field.gd")
var count:=0
var errors:=0

func check(ok:bool,detail:String):
	count+=1
	if not ok:
		errors+=1
		printerr("FAIL ",detail)

func maps():
	for name in ["valley","basin","west","lake"]:
		var data:Dictionary={}
		if name!="valley":
			data=JSON.parse_string(FileAccess.get_file_as_string("res://assets/winter/"+name+"/map.json"))
		var source:=JSON.stringify(data)
		var b:=Battle.new(700,data)
		var old:=1600 if name in ["valley","basin"] else 800
		var n:=b.map.extent
		check(b.map.source_extent==old and n==old*5/4 and b.map.pitch==10.,name+" world size")
		check(b.air.extent==n,name+" flight bounds match terrain")
		check(source==JSON.stringify(data),name+" input untouched")
		var again:=Battle.new(700,b.data)
		check(again.points==b.points and again.data.entries==b.data.entries and again.map.extent==n,name+" scale once")
		var path:String="res://assets" if name=="valley" else "res://assets/winter/"+name
		b.map.load_surface(path+"/lod")
		check(b.map.surface!=null,name+" height")
		var p:=b.points[2]
		check(b.map.unproject(b.map.project(p)).distance_to(p)<2.,name+" projection")
		check(b.map.index(Vector2(n-.1,n-.1))==b.map.tiles.size()-1,name+" far edge")
		var paths:=0
		for side in b.data.entries:
			for gate in side:
				var start:=Vector2(gate[0],gate[1])
				for goal in b.points:
					if not b.map.land.get_id_path(b.map.anchor(start,false),b.map.anchor(goal,false)).is_empty():
						paths+=1
		check(paths==54,name+" gate paths")
		print(name," extent ",n," navigation points ",b.map.land.get_point_count()," paths ",paths)
	check(is_equal_approx(Field.MODEL_SCALE,.79),"model scale")

func probe(root_path:String):
	var grid:=PackedByteArray()
	# Room for the current tank's full direct-fire envelope, including a
	# point just beyond it. The steering exercises still use the same gate.
	grid.resize(200*200)
	var height:=PackedInt32Array()
	height.resize(grid.size())
	var b:=Battle.new(901,{"extent":1600,"grid":grid,"elevation":height,"points":[[120,120,-1]],
		"entries":[[[0,48],[0,120],[0,206]],[[240,48],[240,120],[240,206]]]})
	var model=b.tactics.siting
	var trial:bool="--siting-trial" in OS.get_cmdline_user_args()
	check(model.guard_spacing==trial and model.layers.is_empty()!=trial,"launcher selection")
	check(model.load_model(model.TRIAL),"candidate load")
	check(not model.load_model("res://assets/doctrine.json"),"reject unrelated weights")
	var cases=JSON.parse_string(FileAccess.get_file_as_string(root_path+"/inference.json"))
	var worst:=0.
	for i in cases.inputs.size():
		var got:float=model.predict(b.tactics,PackedFloat32Array(cases.inputs[i]))
		worst=maxf(worst,absf(got-cases.output[i]))
	check(worst<.00001,"inference drift")
	print("max inference delta ",worst)
	var g:=b.groups[0]
	g.size=1
	var u:=b.spawn(g,2,Vector2(87,120))
	var v:=b.spawn(b.groups[1],2,Vector2(185,120))
	b.time=20
	b.weapons.add_contact(v)
	v.seen=19
	check(model.contacts(b,u).is_empty(),"stale index cannot reveal hidden target")
	v.seen=23
	var intel:Array=model.contacts(b,u)
	check(intel.size()==1,"fresh contact")
	var f:PackedFloat32Array=model.features(b,g,u,u.pos,intel,[],1.)
	check(f.size()==24 and f[12]==1 and f[13]==1 and f[15]==1 and f[16]>0,"open sight and usable fire")
	u.seen=40
	v.ammo=0.
	check(f==model.features(b,g,u,u.pos,model.contacts(b,u),[],1.),"no access to own spotting status or enemy ammo")
	b.map.tiles[b.map.index(Vector2(141,120))]=4
	var behind:PackedFloat32Array=model.features(b,g,u,u.pos,intel,[],1.)
	check(behind[11]==1. and behind[12]==0. and behind[13]==0. and behind[15]==0.,"ridge occludes both sides")
	b.map.tiles.fill(0)
	var reach:=0.
	for w:Dictionary in intel[0][3]: reach=maxf(reach,w.range)
	var edge:=u.pos+Vector2.RIGHT*reach
	check(reach>0. and edge.x+1.<b.map.extent,"test straddles the current weapon envelope")
	var in_range:=model.features(b,g,u,u.pos,[[edge-Vector2.RIGHT,135.,Vector2(0,250),intel[0][3]]],[],1.)
	check(in_range[15]==1.,"inside effective range")
	var out_of_range:=model.features(b,g,u,u.pos,[[edge+Vector2.RIGHT,135.,Vector2(0,250),intel[0][3]]],[],1.)
	check(out_of_range[15]==0. and out_of_range[16]==0.,"outside effective range")
	b.map.tiles[b.map.index(u.pos)]=2
	check(model.features(b,g,u,u.pos,intel,[],1.)[9]==1.,"trees")
	b.map.tiles[b.map.index(u.pos)]=3
	check(model.features(b,g,u,u.pos,intel,[],1.)[10]==1.,"buildings")
	b.map.tiles.fill(0)
	g.mode=b.ADVANCE
	u.goals=PackedVector2Array([Vector2(120,120)])
	var hex:=b.map.hex.cell(u.goals[-1])
	b.map.tiles[b.map.index(b.map.hex.point(hex))]=2
	var before:int=model.calls
	model.settle(b.tactics,b,g,u,[])
	model.settle(b.tactics,b,g,u,[])
	check(model.calls==before+1 and u.site_chosen,"one adjustment per order")
	check(b.map.hex.cell(u.goals[-1])==hex and u.goals[-1].distance_to(b.points[0])<57 and b.map.traversable(u.pos,u.goals[-1]),"legal arrival")
	b.assign(g,u,0)
	check(not u.site_chosen,"next order can re-evaluate")
	# A ten-unit mark has room for one file. Rear ranks should not all
	# collapse into the same final hex at the depth limit on open ground.
	g.entry=Vector2(1,120)
	g.size=20
	for i in 19: b.spawn(g,0,Vector2(35,120))
	b.issue(g,b.ADVANCE,PackedVector2Array([Vector2(170,115),Vector2(170,125)]))
	var cells:={}
	var peak:=0
	for member in g.units:
		var id:=b.map.hex.cell(member.goals[-1])
		cells[id]=cells.get(id,0)+1
		peak=maxi(peak,cells[id])
	check(cells.size()>=16 and peak<=2,"short advance line spreads reserves")
	check(g.units[0].goals[-1].distance_to(Vector2(170,120))<10,"retain short front")

func _init():
	maps()
	probe(ProjectSettings.globalize_path("res://../work/field/arrival"))
	print("SITING checks ",count," failures ",errors)
	quit(int(errors>0))