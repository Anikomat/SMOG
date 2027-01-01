extends SceneTree
## Offline orthographic card bake. Uses the battle geometry and native pixel
## grids for both the briefing sheet and the sidebar. No runtime readback.
const Shape=preload("res://view/volume/street_furniture.gd")
const West=preload("res://view/volume/expedition.gd")
const Foot=preload("res://view/volume/west_foot.gd")
const Geo=preload("res://view/volume/geometry.gd")
var vertices:=PackedVector3Array()
var faces:=PackedInt32Array()
var colors:=PackedColorArray()

func add(m:Shape,offset:=Vector3.ZERO):
	for i in m.indices: faces.append(i+vertices.size())
	for p in m.vertices: vertices.append(p+offset)
	colors.append_array(m.colors)

func add_mesh(key:String,offset:=Vector3.ZERO):
	var arrays:=Geo.model(key).surface_get_arrays(0)
	var m:=Shape.new()
	m.vertices=arrays[Mesh.ARRAY_VERTEX]
	m.colors=arrays[Mesh.ARRAY_COLOR]
	m.indices=arrays[Mesh.ARRAY_INDEX]
	add(m,offset)

func build(id:int,era:int):
	vertices.clear()
	faces.clear()
	colors.clear()
	if id in West.INFANTRY:
		var kit:=int({0:0,6:1,7:3}[id])
		add(Foot.weapon(kit,era,true))
		if kit==3:
			var m:=Foot.new()
			m.tripod(Vector3(0,.671,0))
			add(m,Vector3(.094,-.951,0))
	elif id in West.HULLS:
		add_mesh("west%d_%d"%[id,era])
		if not id in West.TRUCKS: add_mesh("mount%d_%d"%[id,era],West.pivot(id,era))
	else:
		add_mesh("wing%d_%d"%[id,era])

func bake(image:Image,origin:Vector2i,size:Vector2i,id:int,era:int):
	var dir:=Vector3(.48,.5,1.).normalized()
	if id==18: dir=Vector3(.43,.285,1.).normalized()
	if id>=21: dir=Vector3(.47,.964,.69).normalized()
	if id in West.INFANTRY:dir=Vector3(.2,.21,1.).normalized()
	var right:=Vector3.UP.cross(dir).normalized()
	var down:=right.cross(dir)
	var points:=PackedVector2Array()
	var depth:=PackedFloat32Array()
	var bounds:=Rect2()
	for p in vertices:
		var projected:=Vector2(p.dot(right),p.dot(down))
		if points.is_empty():bounds.position=projected
		bounds=bounds.expand(projected)
		points.append(projected)
		depth.append(p.dot(dir))
	var scale:=minf(.859*size.x/bounds.size.x,.769*size.y/bounds.size.y)
	for i in points.size():points[i]=(points[i]-bounds.get_center())*scale+Vector2(size)*Vector2(.5,.519)
	var z:=PackedFloat32Array()
	z.resize(size.x*size.y)
	z.fill(-INF)
	var paper:Color=[Color("c2b585"),Color("99a793"),Color("acbbc1")][era]
	for y in size.y:
		for x in size.x:
			var k:=sin(x*.82+y*.7)*.021+cos(y*.24+x*.11)*.025
			var tint:=paper.lightened(.25-.38*y/size.y+k)
			if y>size.y*.70: tint=paper.darkened(.13+k)
			var uv:=Vector2(x,y)/Vector2(size)
			var ridge:=.52+.052*cos(uv.x*11.+era)+.034*sin(uv.x*28.+id)
			if uv.y>ridge:tint=tint.darkened(.12)
			if uv.y>ridge+.12:tint=tint.darkened(.14)
			var grain:=fposmod(x*5.37+y*21.63+sin(x*94.12-y*15.17),1.)
			tint=tint.darkened(grain*.07)
			if ((uv-Vector2(.45,.76))*Vector2(2.9,13.)).length()<1.:tint=tint.darkened(.29)
			if (x+y*37)%17==0:tint=tint.darkened(.035)
			image.set_pixelv(origin+Vector2i(x,y),tint)
	for i in range(0,faces.size(),3):
		var a:=faces[i]
		var b:=faces[i+1]
		var c:=faces[i+2]
		var ab:=points[b]-points[a]
		var ac:=points[c]-points[a]
		var area:=ab.cross(ac)
		if absf(area)<.0001:continue
		var n:=(vertices[b]-vertices[a]).cross(vertices[c]-vertices[a]).normalized()
		if n.dot(dir)<0:n=-n
		var light:=.737+.563*n.dot(Vector3(.33,.91,.29).normalized())
		var tone:=Color(colors[a]*light,1.)
		if colors[a].a>.006 and colors[a].a<.01:tone=Color("dfdab4")
		var low:=Vector2i(points[a].min(points[b]).min(points[c]))
		var high:=Vector2i(points[a].max(points[b]).max(points[c]))
		for y in range(low.y,high.y+1):
			for x in range(low.x,high.x+1):
				var p:=Vector2(x+.5,y+.5)-points[a]
				var v:=p.cross(ac)/area
				var w:=ab.cross(p)/area
				if v<0 or w<0 or v+w>1.:continue
				var dist:=depth[a]+v*(depth[b]-depth[a])+w*(depth[c]-depth[a])
				var at:=x+size.x*y
				if dist<z[at]:continue
				z[at]=dist
				var pattern:=sin(x*.155+y*.351)+cos(x*.09-y*.13)+sin(x*.367+y*.148)
				var shade:=.106 if pattern>1.4 and id<21 else (.031 if (x+y)%2==0 else 0.)
				image.set_pixelv(origin+Vector2i(x,y),tone.darkened(shade))
	for y in range(1,size.y-1):
		for x in range(1,size.x-1):
			var i:=x+y*size.x
			if z[i]==-INF and (z[i+1]!=-INF or z[i-size.x]!=-INF):image.set_pixelv(origin+Vector2i(x,y),Color("393f36"))

func _init(): call_deferred("run")

func run():
	West.install()
	var image:=Image.create(144*5,15*(82+46),false,Image.FORMAT_RGB8)
	for era in 3:
		for id in 25:
			build(id,era)
			var cell:=Vector2i(id%5,id/5+era*5)
			var tile:=Image.create(288,164,false,Image.FORMAT_RGB8)
			bake(tile,Vector2i.ZERO,tile.get_size(),id,era)
			tile.resize(144,82,Image.INTERPOLATE_BILINEAR)
			image.blit_rect(tile,Rect2i(Vector2i.ZERO,tile.get_size()),cell*tile.get_size())
			var chip:=Image.create(120,92,false,Image.FORMAT_RGB8)
			bake(chip,Vector2i.ZERO,chip.get_size(),id,era)
			chip.resize(60,46,Image.INTERPOLATE_BILINEAR)
			image.blit_rect(chip,Rect2i(Vector2i.ZERO,chip.get_size()),cell*chip.get_size()+Vector2i(0,1230))
	Foot.arms.clear()
	Geo.models.clear()
	var dest:="res://assets/nato_cards.png"
	if "--preview" in OS.get_cmdline_user_args(): dest="res://../work/west/proof.png"
	print("NATO cards 75 + 75 ",dest)
	quit(image.save_png(dest))
