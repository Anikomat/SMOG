extends SceneTree
const Main=preload("res://view/main.gd")
const SAMPLES:=3
var ui:Main
var record:=false
var dir:=ProjectSettings.globalize_path("res://../work/combined/")
var stills:=[2,9,18,32,56,66,91,121,140,152,168,190,204,229]
func _init():
	call_deferred("run")
func run():
	record="--record" in OS.get_cmdline_user_args()
	if record: DirAccess.make_dir_recursive_absolute(dir+"portrait")
	ui=Main.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	var sim:=Main.Session.new({"seed":265})
	var b=sim._battle
	b.pilot=[false,false]
	b.air.auto_enabled=false
	var g=b.groups[0]
	g.roster=[7,8]
	g.size=2
	var u=b.spawn(g,7,Vector2(917.306,1483.498))
	var car=b.spawn(g,8,Vector2(914.1613,1487.385))
	var start:Vector2=u.pos
	var target:Vector2=b.environment.props.pos[5006]
	b.issue_many([g.id],b.MOVE,PackedVector2Array([target]))
	ui.frame=sim._snapshot(false)
	ui.live=true
	ui.paused=false
	ui.speed=2
	ui.selected=[0]
	ui.group_roster.folded=false
	ui.cursor=Vector2(-24,-24)
	ui.field.scale_factor=12.7
	ui.field.center=ui.field.project(start)
	ui.field.reframe()
	ui.refresh()
	for j in 45:
		await process_frame
		if j>15 and not ui.field.levels.is_processing(): break
	var count:=0
	var inside:=-1
	var exit_at:=-1
	var riding:=-1
	var walking:=-1
	var phases:={}
	var last:=""
	var ok:=true
	while b.time<230:
		if b.time==173: b.issue_many([g.id],b.MOVE,PackedVector2Array([start]))
		b.step()
		if u.garrison==5006 and inside<0: inside=b.time
		if inside>0 and u.garrison<0 and exit_at<0: exit_at=b.time
		if u.embarked() and riding<0: riding=b.time
		if riding>=0 and not u.embarked() and walking<0: walking=b.time
		ui.frame=sim._snapshot(true)
		ui.refresh(false)
		var label:="foot"
		if u.embarked(): label="aboard"
		elif u.garrison>=0: label="house"
		var row:Dictionary=ui.frame.groups[0]
		if row.people!=u.people.alive+car.people.alive or row.mounted!=int(u.embarked()) or row.housed!=int(u.garrison>=0): ok=false
		if label!=last:
			print("T ",b.time," ",label," units ",row.people," seated ",row.mounted," inside ",row.housed," target ",target)
			last=label
			phases[b.time]=label
		ui.effects.queue_shots(ui.frame,Main.Session.Battle.DT*(1.-1./SAMPLES))
		for i in SAMPLES:
			ui.interp=float(i+1)/SAMPLES
			var t:=float(b.time)+ui.interp-1.
			var progress:=smoothstep(6.,84.,t)-smoothstep(186.,246.,t)*.88
			ui.field.scale_factor=12.7-4.9*smoothstep(9.,32.,t)+5.*smoothstep(68.,131.,t)-4.*smoothstep(187.,217.,t)
			ui.field.center=ui.field.project(start).lerp(ui.field.project(target),progress)+Vector2(-4,1.)
			ui.field.reframe()
			ui.field.present(ui.frame,ui.interp)
			ui.conditions.inspect=(t>=144. and t<171.) and row.housed>0
			ui.cursor=ui.roof_point(ui.frame.indoor.values()[0])+Vector2(1.,3.) if ui.conditions.inspect else Vector2(-26,-26)
			ui.queue_redraw()
			if record or i==SAMPLES-1 and stills.has(b.time):
				await process_frame
				await RenderingServer.frame_post_draw
				var frame:=root.get_texture().get_image()
				if record: frame.save_jpg(dir+"portrait/%04d.jpg"%count,.985)
				if i==SAMPLES-1 and stills.has(b.time): frame.save_png(dir+"lift"+str(b.time)+".png")
				count+=1
			ui.effects.advance(Main.Session.Battle.DT/SAMPLES)
	print("TRAVEL ",count," frames | ",riding," -> ",walking," -> ",inside," -> ",exit_at," count check ",ok)
	quit(int(not(ok and riding>0 and riding<walking and walking<inside and inside<exit_at)))
