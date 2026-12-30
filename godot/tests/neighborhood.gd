extends SceneTree
## Controlled visual checks of the shipping maps. The map tour lifts fog
## and hides HUD. The final take places opposing squads in a maintenance
## yard, then uses Battle.step and ordinary shot and wound resolution.
const Main=preload("res://view/main.gd")
const Battle=preload("res://sim/battle.gd")
const Props=preload("res://sim/field_objects.gd")
class Lens extends Main:
	func _draw():
		if not frame.is_empty(): draw_fire()

const YARD:=Vector2(359.5,394.5)
const LAYOUT:=[
	["plains","roofs",Vector2(802,778),Vector2(823,787),12.25,16.65,120],
	["west","clock",Vector2(488,224.7),Vector2(498,228),13.25,21.5,90],
	["freight","sheds",Vector2(685,317),Vector2(710,312),5.55,9.25,108],
	["freight","turn",Vector2(428,405),Vector2(436,411),16.,23.,84],
	["freight","bus",Vector2(653,394),Vector2(655,401),18.,24.,78],
	["freight","garage",Vector2(338,398),Vector2(339,397),15.,19.,144],
	["freight","yard",Vector2(353,387),Vector2(356,389.5),18.,24.,84],
]
var ui:Lens
var failures:=0
var checks:=0
var index:=0
var folder:=ProjectSettings.globalize_path("res://../work/architecture/local/film/")
var args:=OS.get_cmdline_user_args()
var record:="--record" in args
var photos:="--capture" in args
var current:=""
var booklet:="--handbook" in args
# Choose a profile view of one individual in this deterministic yard event.
# The short lead-in keeps the last standing pose in the exported strip.
const PEOPLE:=[[149,458.4525,501.2465,0,0],[173,449.7071,492.6915,3,1]]
var person:=0
var drawings:=ProjectSettings.globalize_path("res://../work/architecture/")
var facades:Image
var strip:Image
var takes:=0

func _init(): call_deferred("run")

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		failures+=1
		if failures<18: printerr("FAIL ",what)

func spawn(b,side:int,kind:int,p:Vector2):
	var g=b.groups[side]
	g.size+=1
	g.roster.append(kind)
	return b.spawn(g,kind,p)

func deploy(b,case_id:int):
	b.pilot=[false,false]
	b.air.auto_enabled=false
	var dir:=Vector2.from_angle([-PI*.19,.342,PI*.253,-PI*.345][case_id%4])
	var gap:float=[8.75,11.,14.][case_id/4%3]
	for side in 2:
		var a:Vector2=YARD*b.map.world_scale+dir*gap*(1. if side else -1.)
		var members:int=2 if case_id>=12 else 1
		for k in members:
			spawn(b,side,0 if k==0 else 6,a+dir.orthogonal()*(k*3.8))
		b.issue(b.groups[side],b.HOLD,PackedVector2Array([a]))

func range_test():
	var data:=Main.Maps.load_map(Main.Maps.folder("freight"))
	for k in 24:
		var b:=Battle.new(int(data.seed),data)
		deploy(b,k)
		var shots:=PackedInt32Array()
		var prev:=0
		for n in 240:
			b.step()
			if b.environment.remains.serial!=prev:
				shots.append(b.time)
				prev=b.environment.remains.serial
		print("line ",k," fired ",b.weapons.fired," losses ",prev," at ",shots," rows ",b.environment.remains.snapshot().rows.map(func(d):return [d.tick,d.kit,d.p,d.witnessed]))
	quit()

func open_stage(key:String):
	if current==key: return
	if ui:
		ui.queue_free()
		await process_frame
		await process_frame
	Main.map_folder=Main.Maps.folder(key)
	ui=Lens.new()
	root.add_child(ui)
	ui.set_process_input(false)
	ui.set_process(false)
	ui.paused=false
	ui.live=true
	ui.cursor=Vector2(-120,-120)
	ui.selected.clear()
	current=key
	check(ui.field.volume!=null,"3D")
	check(ui.session.data.map_id==key,"map "+key)
	await process_frame

func camera(p:Vector2,zoom:float,height:float,reveal:bool):
	var f:=ui.field
	f.center=f.project(p*f.map.world_scale)-Vector2(0.,height)
	f.scale_factor=zoom
	f.reframe()
	if reveal:
		f.reveal(ui.frame)
		f.eyes.fill(Color.WHITE)
		f.fog.fill(Color.WHITE)
		f.fog_texture.update(f.fog)
	f.present(ui.frame,ui.interp)
	ui.queue_redraw()

func still(tag:String,warm:=false):
	var f:=ui.field
	if warm:
		for n in 120:
			await process_frame
			if n>7 and not f.levels.is_processing(): break
		f.volume.redraw()
		ui.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	if booklet:
		var image:=root.get_texture().get_image()
		if image.get_format()!=Image.FORMAT_RGB8: image.convert(Image.FORMAT_RGB8)
		if tag.begins_with("damage"):
			var j:=int(tag.right(1))
			facades.blit_rect(image,Rect2i(138,135,1024,576),Vector2i(j%2*1024,j/2*576))
		elif tag=="figure":
			strip.blit_rect(image,Rect2i(530,382,240,135),Vector2i(takes%10*240,takes/10*135))
			takes+=1
		return
	if not record and (not photos or tag==""): return
	var pic:=root.get_texture().get_image().get_region(Rect2i(10,90,1280,720))
	if tag!="" and photos: check(pic.save_png(folder+tag+".png")==OK,"still "+tag)
	if record:
		check(pic.save_jpg(folder+"frames/%04d.jpg"%index,.987)==OK,"frame "+str(index))
		index+=1

func tour(spec:Array):
	var key:String=spec[0]
	var name:String=spec[1]
	await open_stage(key)
	var b=ui.session._battle
	var f:=ui.field
	var length:int=spec[6]
	var home:=-1
	var garage:=name=="garage"
	if garage:
		home=b.map.structures.first(Vector2(337,398)*1.25,Vector2(337,398)*1.25).y
		check(home>=0,"real garage")
		if home<0: return
		check(b.environment.props.style[home]==23,"maintenance bays")
	var start:int=b.time
	var n:=0
	for j in length:
		var marker:=j==0 or j==length/2 or j==length-1
		var damage:=garage and j in [30,66,102]
		if j%6==0:
			b.time+=1
			b.environment.step(b)
			if damage:
				n+=1
				b.environment.damage(home,b.environment.props.full[home]*[0.,.31,.36,1.][n],false)
			ui.frame=ui.session._snapshot(true)
			ui.refresh(false)
		if not record and not marker and not damage and not (garage and j in [18,57,93,137]): continue
		var frac:=float(j)/(length-1)
		if booklet: frac=.62
		var p:Vector2=spec[2].lerp(spec[3],frac)
		ui.interp=((j%6)+1.)/6.
		if j==0: f.landscape.aftermath.dirty=true
		camera(p,lerpf(spec[4],spec[5],smoothstep(0.,1.,frac)),4.1 if name in ["roofs","clock","sheds","garage"] else .87,true)
		var tag:=name+str(j) if marker else ""
		if garage and j in [18,57,93,137]:
			tag="damage"+str(n)
			check(f.landscape.known[home]==n,"visible damage "+str(n))
			check(f.map.structures.closed[home]==(n<3),"obstruction "+str(n))
			var dim:Vector3=b.environment.props.sizes[home]
			var on_screen:=f.screen(b.environment.props.pos[home])-Vector2(0,dim.z*[.73,.51,.19,.076][n]*f.scale_factor)
			check(f.landscape.pick(on_screen)==home,"pick current mesh "+str(n))
		await still(tag,j==0)
	print("TAKE ",name," ",start,"-",b.time," frames ",index," view ",f.volume.statistics())

func engagement():
	await open_stage("freight")
	var b=ui.session._battle
	var f:=ui.field
	deploy(b,15)
	# Combatants now have double health. --probe records the ordinary
	# hits at 149, 154, 168, 173 and 176 in this unmodified firefight.
	var first:=145
	var samples:=6
	var tally:=0
	for tick in range(1,first+42):
		b.step()
		ui.frame=ui.session._snapshot(true)
		ui.refresh(false)
		if tick<first:
			ui.effects.advance(Battle.DT)
			continue
		ui.effects.queue_shots(ui.frame,Battle.DT*(1.-1./samples))
		for sub in samples:
			ui.interp=float(sub+1)/samples
			var when:=(tick-first)*samples+sub
			var frac:=when/251.
			var p:=Vector2(360.5,395.1).lerp(Vector2(359.9,394.8),frac)
			if booklet:
				var ref:Array=PEOPLE[person]
				var opening:int=ref[0]-3
				camera(Vector2(ref[1],ref[2])/f.map.world_scale,24.,.32,false)
				if tick>=opening and tick<opening+15: await still("figure",tick==opening and sub==0)
			else: camera(p,lerpf(21.3,24.,smoothstep(.04,.59,frac)),.53,false)
			if not booklet and (record or (sub==2 and tick in [145,148,149,150,153,154,155,158,165,168,170,173,176,179,186])):
				await still("fight"+str(tick) if sub==2 else "",when==0 or (not record and tick==first))
			tally=maxi(tally,f.landscape.aftermath.active.size())
			ui.effects.advance(Battle.DT/samples)
	var count:int=b.environment.remains.serial
	var layer=f.landscape.aftermath
	print("YARD tick ",b.time," shots ",b.weapons.fired," deaths ",count," in sight ",layer.moves," peak ",tally," resting ",layer.bodies)
	check(b.weapons.fired>50 and count>=3,"active firefight")
	check(tally>=2 and layer.moves>=3,"witnessed overlapping casualties")
	check(layer.active.is_empty(),"no suspended joints")
	if booklet:
		var deaths:Array=b.environment.remains.snapshot().rows
		var ref:Array=PEOPLE[person]
		if ref[3]>=deaths.size(): check(false,"missing recorded subject")
		else:
			var actual:Dictionary=deaths[ref[3]]
			check(actual.tick==ref[0] and actual.kit==ref[4] and actual.p.distance_to(Vector2(ref[1],ref[2]))<.05,"captured correct individual")
	if photos:
		var ledger:=[]
		for d in b.environment.remains.snapshot().rows:
			ledger.append([d.id,d.team,d.p.x,d.p.y,d.tick,d.kit,d.witnessed])
		var file:=FileAccess.open(folder+"encounter.json",FileAccess.WRITE)
		file.store_string(JSON.stringify({"shots":b.weapons.fired,"fallen":ledger,"animations":layer.moves,"frames":index}))

func close_stage():
	if ui:
		ui.queue_free()
		await process_frame
		await process_frame
	current=""
	ui=null

func run():
	if "--probe" in args:
		range_test()
		return
	if booklet:
		DirAccess.make_dir_recursive_absolute(drawings)
		facades=Image.create(2048,1152,false,Image.FORMAT_RGB8)
		await tour(LAYOUT[5])
		await close_stage()
		check(facades.save_png(drawings+"garage.png")==OK,"four-stage plate")
		for n in PEOPLE.size():
			person=n
			takes=0
			strip=Image.create(2400,1215,false,Image.FORMAT_RGB8)
			await engagement()
			await close_stage()
			check(takes==90,"three seconds of motion")
			check(strip.save_png(drawings+["fall.png","fall_mg.png"][person])==OK,"motion plate")
	else:
		if photos or record: DirAccess.make_dir_recursive_absolute(folder+"frames")
		for spec in LAYOUT:
			if "--just-fight" not in args: await tour(spec)
		await close_stage()
		await engagement()
		await close_stage()
	if record and "--just-fight" not in args: check(index==960,"complete takes")
	print("NEIGHBORHOOD checks ",checks," frames ",index," failures ",failures)
	quit(int(failures>0))
