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
	for n in [0,-2,65536,3201]:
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
