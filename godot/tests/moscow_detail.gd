extends "res://tests/moscow_ui.gd"
## Real map, renderer, elevation and obstacle catalogue. No placement stubs.
const Works=preload("res://view/volume/fieldworks.gd")
# Only the grass material's clock changes between the two exposures.
func check_breeze():
	var mat:ShaderMaterial=f.volume.meadow.material
	var original:Vector2=mat.get_shader_parameter("breeze")
	var clock:float=mat.get_shader_parameter("seconds")
	mat.set_shader_parameter("breeze",Vector2(8.,-3.))
	var frames:Array[Image]=[]
	for t:float in [0.,.9]:
		mat.set_shader_parameter("seconds",t)
		f.volume.redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		frames.append(f.volume.window.get_texture().get_image())
	var delta:=0
	var size:=frames[0].get_size()
	for y in range(0,size.y,3):
		for x in range(0,size.x,3):
			if absf(frames[0].get_pixel(x,y).g-frames[1].get_pixel(x,y).g)>.013: delta+=1
	print("WIND changed samples ",delta)
	check(delta>150,"animated grass with fixed camera")
	mat.set_shader_parameter("breeze",original)
	mat.set_shader_parameter("seconds",clock)

func shoot(p:Vector2,z:float,tag:String):
	var start:=Time.get_ticks_usec()
	await show_at(p,z,"south-"+tag)
	var v=f.volume
	print("DETAIL ",tag," ",p/1.25," ",v.statistics()," grass ",v.meadow.triangles," / ",v.meadow.groups,"  elapsed ms ",(Time.get_ticks_usec()-start)/1000)
	check(v.focus.visible==(z>4.5 and f.landscape.enhanced),"selective focus "+tag)
	check(v.meadow.enabled==(z>8.),"grass LOD "+tag)

func run():
	set_field_viewport()
	var folder:=Maps.folder("moscow")
	game=Session.new(Maps.load_map(folder,true))
	root.add_child(f)
	f.setup(game.terrain,folder,game.scenery,true)
	var v=f.volume
	var d=v.districts
	state=game._snapshot(false)
	var street=v.streets
	var counts:=PackedInt32Array()
	counts.resize(Works.Kind.size())
	var samples:={}
	var best:={}
	for entry:Dictionary in v.forts.records:
		var k:int=entry.kind
		counts[k]+=1
		var at:Vector2=entry.reserve[0]
		var variety:={}
		var score:=0
		for j in v.forts.bins.get(Vector2i((entry.projected/v.forts.BUCKET).floor()),[]):
			var other:Dictionary=v.forts.records[j]
			if entry.projected.distance_squared_to(other.projected)>450.: continue
			variety[other.kind]=true
			score+=1
		score+=variety.size()*8
		if score>best.get(k,0):
			best[k]=score
			samples[k]=at
	print("PLACED streets ",street.road_count," junctions ",street.junction_count," furniture ",street.model_counts," fortifications ",counts)
	check(not counts.has(0),"all wall, fence and checkpoint models placed")
	for i in street.model_counts.size(): check(street.model_counts[i]>0,"street model "+str(i))
	print("PLACES sports ",v.sports.records.size()," freight ",v.freight.records.size()," courts ",v.courts.records.size())
	check(v.sports.records.size()>50 and v.freight.records.size()>100 and v.courts.records.size()>100,"populated facilities")
	var profiles:={}
	var housing:={}
	for code:int in d.sites:
		if code: profiles[code]=true
	var variants:={}
	for i in d.apartments.size():
		var code:int=d.apartments[i]
		if code:
			housing[code]=true
			variants[code*10+d.roof_kit(i)]=true
	print("ROOFS ",variants.size()," quays ",v.quays.records.size()," parterre bins ",v.promenade.bins.size())
	check(variants.size()>150,"roof kit diversity")
	print("PROFILE site ",profiles.size()," housing ",housing.size())
	await shoot(Vector2(2500,2500),.126,"wide")
	check(street.count==0 and v.meadow.groups==0,"overview culling")
	await shoot(Vector2(1341,1823)*1.25,11.8,"court")
	check(v.sports.groups>0,"mini pitch geometry")
	await shoot(Vector2(2000,1847)*1.25,13.,"fountain")
	check(v.promenade.triangles>0,"civic gardens")
	await shoot(v.Quays.bank(1460.,-1.)*1.25,14.,"quay")
	check(v.quays.triangles>0,"bank masonry")
	await shoot(Vector2(2320,2320)*1.25,5.45,"stadium")
	await shoot(Vector2(3036,371)*1.25,13.5,"freight")
	check(v.freight.triangles>0,"rolling stock")
	for row in v.courts.records:
		if row[0]==0:
			var base:Vector3=row[1].origin
			await shoot(Vector2(base.x,base.z)*.70710678,21.,"playground")
			check(v.courts.triangles>0,"playground geometry")
			break
	await shoot(Vector2(1358,1806)*1.25,22.,"grass")
	check(v.meadow.triangles>0,"grass submitted")
	await check_breeze()
	for k in [Works.Kind.TOWER,Works.Kind.WIRE,Works.Kind.CHECKPOINT,Works.Kind.OBSTACLE]:
		if samples.has(k): await shoot(samples[k],17.,Works.Kind.keys()[k].to_lower())
	var stop:=Vector2.ZERO
	var distance:=INF
	for e in street.entries:
		if e.get("kind",-1)!=6: continue
		var dist:float=e.p.distance_squared_to(Vector2(1840,1680)*1.25)
		if dist<distance:
			stop=e.p
			distance=dist
	await shoot(stop,19.,"bus")
	for k in [8,9]:
		var near:Vector2=stop
		var dist:=INF
		for e in street.entries:
			if e.kind==k and e.p.distance_squared_to(stop)<dist:
				near=e.p
				dist=near.distance_squared_to(stop)
		await shoot(near,24.,"kiosk" if k==8 else "kvass")
	await shoot(Vector2(1830,1670)*1.25,15.,"junction")
	await shoot(Vector2(2936,2000)*1.25,5.2,"bridge")
	await shoot(Vector2(410,3450)*1.25,1.8,"park")
	game._apply(["hour",20.5])
	state=game._snapshot(false)
	await shoot(stop,14.,"evening")
	check(street.lights.any(func(l): return l.visible),"street lighting")
	f.landscape.set_quality(false)
	await shoot(stop,14.,"economy")
	check(not street.lights.any(func(l): return l.visible),"quality switch")
	print("SOUTH checks ",checks," failures ",failures)
	quit(int(failures>0))
