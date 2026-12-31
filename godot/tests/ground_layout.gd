extends SceneTree
## Source data contract and compatibility checks. Run --large after
## node work/ground/bake.cjs --large for maximum-size generator fixtures.
const Ground=preload("res://view/ground_materials.gd")
const Maps=preload("res://sim/map_catalog.gd")
var checks:=0
var failures:=0
var records:=0

func check(ok:bool,note:String):
	checks+=1
	if ok:return
	failures+=1
	if failures<12: printerr("FAIL ",note)

func read(path:String) -> Dictionary:
	var content=JSON.parse_string(FileAccess.get_file_as_string(path))
	if content is Dictionary:return content
	check(false,"invalid asset "+path)
	return {}

func survey(name:String,data:Dictionary):
	var art:=Ground.new()
	var n:=int(data.extent)
	var info:Dictionary=data.ground
	var mask:Image=Ground.read_cover(info.mask,n)
	check(mask!=null and mask.get_width()==mini(3200,2*n),"cover dimensions "+name)
	if not mask:return
	check(mask.get_format()==Image.FORMAT_RG8,"two bytes per sample")
	for row in info.paths:
		check(Ground.numeric(row,6) and row[4]>=0. and row[4]<=3. and row[4]==roundf(row[4]) and row[5]>=0.,"route "+name)
	for row in info.plots:
		var axis:=Vector2(row[2],row[3])
		check(Ground.numeric(row,7) and absf(axis.length_squared()-1.)<.01 and row[6]>=0. and row[6]<=5. and row[6]==roundf(row[6]),"crop "+name)
	if name=="freight":
		var yard:=mask.get_pixel(719,789)
		var strip:=mask.get_pixel(1152,840)
		var tract:=mask.get_pixel(1152,788)
		check(yard.r>.95 and yard.g>.95,"hardstand at repair facility")
		check(strip.r==0. and strip.g<.1,"bridge gap below roadway")
		check(tract.g<.5 and tract.r>.1,"river upstream of bridge")
		check(mask.get_pixel(870,805).r<.72,"no parking spaces on the verge")
		check(info.industrial and info.paths.any(func(item):return item[4]==3),"freight rails")
	elif name=="moscow":
		var finishes:={}
		for item in info.plots: finishes[int(item[6])]=true
		check(finishes.size()==6 and info.plots.size()>600,"Moscow surface palette")
		check(info.terraces.size()>=110 and info.retail.size()>1400,"Moscow street blocks")
		for item in info.retail:
			check(Ground.numeric(item,5) and item[2]>=0 and item[2]<=57,"Moscow street prop")
		check(info.industrial and info.widths.size()==info.paths.size(),"Moscow road widths")
		check(info.coverage.tiles.size()==400 and info.coverage.districts.size()==49,"Moscow survey")
		var rail_count:=0
		for rail in info.paths:
			if rail[4]!=3: continue
			rail_count+=1
			var start:=Vector2(rail[0],rail[1])
			var end:=Vector2(rail[2],rail[3])
			check(start.y==0. or end.y==n,"rail access at map edge")
			for i in info.paths.size():
				var path=info.paths[i]
				if path[4]==3: continue
				var a:=Vector2(path[0],path[1])
				var b:=Vector2(path[2],path[3])
				var near:=Geometry2D.get_closest_points_between_segments(start,end,a,b)
				check(near[0].distance_to(near[1])>info.widths[i]+5.5,"rail clear of road and sidewalk")
		check(rail_count==6 and info.yards.size()==2,"two industrial railheads")
		var tee:=0
		var hub:=0
		for walk in info.walks:
			var p:=Vector2(walk[0],walk[1])
			var d:=Vector2(walk[2],walk[3])
			check(Ground.numeric(walk,5) and absf(d.length_squared()-1.)<.001,"straight curb crossing")
			if p.distance_to(Vector2(3600,2000))<16.:
				tee+=1
				check(d.y>=0.,"no phantom fourth arm on T")
			if p.distance_to(Vector2(1040,2800))<16.: hub+=1
		check(tee==3 and hub==4,"crosswalks follow street arms")
		check(info.pitches.size()>50 and info.streets.size()>100,"Moscow street and sports layout")
		check(mask.get_pixel(2368,960).g<.5 and mask.get_pixel(1600,1600).g>.9,"river and plaza coverage")
	else:check(not info.industrial,"local lanes only "+name)
	var t:=Time.get_ticks_usec()
	art.build(info,n)
	var elapsed:=(Time.get_ticks_usec()-t)*.001
	check(art.side==ceili(n/Ground.CELL) and art.lookup!=null and art.cover!=null,"alignment texture "+name)
	check(art.plots==info.plots.size() and art.spans==info.paths.size(),"all records "+name)
	check(art.clipped==0 and art.busy<=Ground.NEARBY,"bounded lookup "+name)
	check(art.entries<=Ground.ENTRY_LIMIT,"storage cap "+name)
	print("SURVEY %s paths %d plots %d entries %d peak %d clipped %d ms %.2f"%[name,art.spans,art.plots,art.entries,art.busy,art.clipped,elapsed])
	records+=art.spans+art.plots

func compatibility():
	var art:=Ground.new()
	var path:=[5.,5.,94.,100.,2.,0.]
	var field:=[124.,98.,1.,0.,4.,10.,3.]
	var old:={"version":1,"paths":[path],"plots":[field]}
	art.build(old,800)
	check(art.lookup!=null and art.cover==null,"older table still usable")
	check(art.spans==1 and art.plots==1,"separate road and plot")
	art.build({},800)
	check(art.side==0 and art.lookup==null and art.cover==null,"no stale table for maps predating detail")
	for bad in [
		{"version":0,"paths":[path],"plots":[field]},
		{"version":1,"paths":"invalid","plots":[]},
		{"version":1,"paths":[[0,0,0,0,0,0],[8,2,55,8,3.5,5],[0,0,INF,2,1,0],null,{}],"plots":[["A"],[0,2,0.,0.,9,2,3]]},
		{"version":1,"paths":[],"plots":[]}
	]:
		art.build(bad,800)
		check(art.side==0 and art.lookup==null,"invalid extra data ignored")
	for n in [0,-2,65536,4001]:
		art.build(old,n)
		check(art.side==0 and art.lookup==null,"invalid extent guard")
	var too_many:=[]
	too_many.resize(2501)
	too_many.fill(path)
	art.build({"version":1,"paths":too_many,"plots":[]},800)
	check(art.lookup==null,"excess path array ignored")
	var dims:=PackedByteArray()
	dims.resize(34)
	dims.encode_u32(0,0x474e5089)
	dims.encode_u32(12,0x52444849)
	dims.encode_u32(16,0xffffffff)
	check(Ground.read_cover(Marshalls.raw_to_base64(dims),800)==null,"reject mismatched image size")
	check(Ground.read_cover(null,800)==null and Ground.read_cover("abc",800)==null,"absent mask is optional")

func _init():
	compatibility()
	for item in Maps.presets:
		var dir:String="res://assets/"+(item.folder+"/" if item.folder!="" else "")+"lod/"
		var levels:=read(dir+"levels.json")
		var surface:=read(dir+"surface3d/layout.json")
		check(levels.get("surface_build")==surface.get("surface_build"),"matching art version "+item.id)
		check(levels.extent==surface.extent,"matching world scale "+item.id)
		survey(item.id,levels)
	if "--large" in OS.get_cmdline_user_args():
		for seed in [74219,93452,52523,3821]:
			var file:="res://../work/ground/local/large/cover-%d.json"%seed
			survey(str(seed),read(ProjectSettings.globalize_path(file)))
	print("GROUND LAYOUT checks ",checks," records ",records," failures ",failures)
	quit(int(failures>0))
