extends SceneTree
## Seven cuts from a single standard Freight match. 30 fps at 10 game
## ticks per second. No unit spawns, artificial sightings or rule overrides.
const Main=preload("res://view/main.gd")
const SAMPLES:=3
const LENGTH:=60
const SHOTS:=[
	[20,Vector2(52,487),Vector2(82,489),2.85,3.54],
	[128,Vector2(101,507),Vector2(172,506),4.94,5.62],
	[327,Vector2(366,488),Vector2(386,457),3.75,4.46],
	[686,Vector2(383,390),Vector2(444,404),3.29,3.83],
	[945,Vector2(439,390),Vector2(479,400),2.77,2.34],
	[1042,Vector2(476,496),Vector2(596,366),.65,1.50],
	[1102,Vector2(-34,8),Vector2(40,-10),2.18,3.90]]
var aa_focus:=Vector2.ZERO
var visible_mark:=false
var folder:=ProjectSettings.globalize_path("res://../work/ingame/local/reel/")
var ui:Main
var record:=false
var index:=0

func _init():
	if DisplayServer.get_name()=="headless":
		print("Use a rendering backend for this optional recording.")
		quit()
		return
	call_deferred("run")

func render(k:int,frame:int):
	var shot:Array=SHOTS[k]
	var t:=float(frame)/(LENGTH*SAMPLES-1)
	var p:Vector2=shot[1].lerp(shot[2],t)
	if k==6: p+=aa_focus
	ui.field.center=ui.field.project(p)
	ui.field.scale_factor=lerpf(shot[3],shot[4],smoothstep(0.,1.,t))
	ui.field.reframe()
	ui.field.present(ui.frame,ui.interp)
	ui.queue_redraw()
	if frame<SAMPLES:
		for i in 65:
			await process_frame
			if not ui.field.levels.is_processing() and i>3: break
	await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if frame/SAMPLES in [0,29,LENGTH-1] and ui.interp>=1.:
		print("shot ",k," tick ",ui.frame.tick," links ",ui.signals.links," markings ",ui.signals.brackets," shots ",ui.frame.shots.size()," flight ",ui.air_panel.selected," strikes vs AA ",ui.frame.air.stats.flak_strikes)
		if img.save_png(folder+"take%d_%d.png"%[k,frame/SAMPLES])!=OK: quit(1)
		if k==6 and frame/SAMPLES==0:
			var targeted:=false
			for plane in ui.frame.air.planes:
				if plane.team or plane.flight!=ui.air_panel.selected or not plane.get("flak",false): continue
				var at:=ui.field.screen(plane.strike)
				if not Rect2(18,78,1250,630).has_point(at): continue
				var corners:=0
				for x in [-8,8]:
					for y in [-8,8]:
						var pixel:=img.get_pixelv(Vector2i(at)+Vector2i(x,y))
						if pixel.r>.77 and pixel.g>.60 and pixel.b<.56: corners+=1
				if corners>=3: targeted=true
			print("Visible AA target: ",targeted)
			visible_mark=targeted
	if record:
		if img.save_jpg(folder+"frames/%04d.jpg"%index,.985)!=OK: quit(1)
		index+=1

func run():
	record="--record" in OS.get_cmdline_user_args()
	if "--street-review" in OS.get_cmdline_user_args(): folder=ProjectSettings.globalize_path("res://../work/architecture/local/formations/")
	DirAccess.make_dir_recursive_absolute(folder+"frames")
	Main.map_folder=Main.Maps.folder("freight")
	ui=Main.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	var sim:=Main.Session.new(Main.Maps.load_map(Main.map_folder))
	var b:=sim._battle
	b.pilot=[true,true]
	ui.live=true
	ui.paused=false
	ui.speed=2
	ui.message=""
	ui.cursor=Vector2(-20,-20)
	ui.selected=[0]
	ui.frame=sim._snapshot(false)
	ui.refresh()
	for k in SHOTS.size():
		var start:int=SHOTS[k][0]
		while b.time<start-1:
			b.step()
			sim._snapshot(true)
			ui.effects.advance(Main.Battle.DT)
		ui.show_service=k==4
		ui.group_roster.folded=k in [1,2,5,6]
		ui.air_panel.toggle(ui,k>=5)
		# The exact frame changes when terrain, goals or flight plans change.
		# Keep this one continuous simulation and seek a public AA lock.
		var wanted:=-1
		if k==6:
			while b.time<3300 and wanted<0 and b.winner<0:
				b.step()
				ui.frame=sim._snapshot(true)
				for plane in ui.frame.air.planes:
					if plane.team or not plane.get("flak",false) or not plane.has("strike"): continue
					wanted=plane.flight
					aa_focus=plane.strike
					break
				if wanted<0: ui.effects.advance(Main.Battle.DT)
			if wanted<0:
				printerr("No visible AA lock in the live match")
				quit(1)
				return
		for j in LENGTH:
			if wanted<0 or j>0:
				b.step()
				ui.frame=sim._snapshot(true)
			ui.refresh(false)
			if wanted>=0 and j==0:
				ui.act("jet_select",wanted)
			elif ui.air_mode and j==0:
				for crew in ui.frame.air.crews:
					if crew.kind==Main.Battle.Catalog.STRIKER:
						ui.air_panel.pick(ui,crew)
						break
			ui.effects.queue_shots(ui.frame,Main.Battle.DT*(1.-1./SAMPLES))
			for i in SAMPLES:
				ui.interp=float(i+1)/SAMPLES
				if record or (i==SAMPLES-1 and j in [0,29,LENGTH-1]):
					await render(k,j*SAMPLES+i)
				ui.effects.advance(Main.Battle.DT/SAMPLES)
	print("REEL ",index," frames, ticks ",b.time," score ",b.scores," shots ",b.weapons.fired," lifts ",b.transport.pickups," rebuilds ",b.replacements_paid)
	quit(int(not visible_mark or (record and index!=SAMPLES*LENGTH*SHOTS.size())))
