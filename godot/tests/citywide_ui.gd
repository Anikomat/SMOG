extends "res://tests/moscow_ui.gd"
## Every 500 m square is checked against the instantiated asset layers.
const SHOTS:=[
	[1057,2797,7.9,"gate-g"],[1040,2800,15.,"junction"],[3600,2000,16.,"tee"],[2240,2000,15.,"tee2"],[3310,2000,15.,"oblique-tee"],
	[1052,1193,7.9,"gate-f"],[1080,2800,14.,"garden"],[1101,2761,11.,"avenue"],[1055,2746,13.,"belt"],[3180,2796,8.,"eastgate"],
	[813,1298,13.,"factory"],[805,1287,22.,"pipes"],[3470,2497,15.,"mills"],
	[2205,3405,10.,"plant"],[585,3395,20.,"yard"],
	[3036,337,12.,"rail"],[3040,371,20.,"platform"],[2088,3510,16.,"station"],
	[2092,3730,12.,"southline"],[3036,543,13.,"buffers"],[3050,295,17.,"loading"],
	[3000,1216,15.,"pylon"],[2976,2021,10.,"bridgehead"],[3000,2816,14.,"wharf"],
	[2735,450,14.,"northbank"],[3002,3500,13.,"marsh"],[2931.345,1460,18.,"quay"],
	[1895,2500,19.,"arches"],[1884,2623,17.,"historic"],[1960,1712,13.,"lanterns"],
	[1650,445,16.,"estates"],[2080,2914,19.,"garage"],[2308,3901,16.,"estateedge"],
	[1518,3437,17.,"village"],[1713,97,23.,"dacha"],[743,416,16.,"fences"],
	[1493,3461,21.,"trail"],[464,2367,20.,"grove"],[2460,225,16.,"woodland"]
]

func run():
	set_field_viewport()
	var folder:=Maps.folder("moscow")
	game=Session.new(Maps.load_map(folder,true))
	root.add_child(f)
	f.setup(game.terrain,folder,game.scenery,true)
	game._apply(["hour",14.])
	state=game._snapshot(false)
	var v=f.volume
	var street=v.streets
	var seen:=PackedInt32Array()
	seen.resize(400)
	var dry:=true
	for e:Dictionary in street.entries:
		if e.kind<34: continue
		var p:Vector2=e.p
		seen[floori(p.x/250.)+20*floori(p.y/250.)]+=1
		if f.map.tiles[f.map.index(p)] in [5,6]: dry=false
	check(dry,"new props clear water and bridges")
	for i in seen.size(): check(seen[i]>0,"city cell "+str(i))
	var quays:={}
	for rec in v.quays.records: quays[rec.kind]=quays.get(rec.kind,0)+1
	print("SURVEY streets ",street.model_counts," coverage ",400-seen.count(0)," / 400 minimum ",Array(seen).min())
	print("SURVEY freight ",v.freight.placed," quays ",quays)
	for kind in range(13): check(v.freight.placed.get(kind,0)>0,"freight asset "+str(kind))
	for kind in 8: check(quays.get(kind,0)>0,"river asset "+str(kind))
	for kind in range(34,street.MODEL_COUNT):
		check(street.model_counts[kind]>0 and street.meshes[kind].get_surface_count()>0,"model "+str(kind))
	var homes:=0
	var old:=0
	for id in v.districts.sites:
		if id/1000==v.districts.Sites.Kind.COTTAGE: homes+=1
		if id/1000==v.districts.Sites.Kind.HISTORIC: old+=1
	print("SURVEY old ",old," cottages ",homes)
	check(homes>=100 and old>=100,"city block profiles")
	for s in SHOTS:
		await show_at(Vector2(s[0],s[1])*1.25,s[2],"city-"+s[3])
		check(v.focus.visible,"miniature focus "+s[3])
		print("SURVEY ",s[3]," ",v.statistics())
	print("CITYWIDE checks ",checks," failures ",failures)
	quit(int(failures>0))
