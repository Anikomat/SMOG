extends SceneTree
# Test the real viewport, HUD, picking, and snapshots from this encounter.
const Main=preload("res://tests/fixtures/field_view.gd")
const Readout=Main.FireReadout
var ui:Main
var folder:=ProjectSettings.globalize_path("res://../work/positions/render/")
var failures:=0
var checks:=0
var saved:={}
var scenes:={}
# Viewport samples for the current map and model. Leave the historical
# training/replay cases unchanged. No hard-coded positions after deployment.
const VIEW_CASES:=[
	{"origin":Vector2(806,384),"start":37,"unit":5,"zoom":12.},
	{"origin":Vector2(695,979),"start":120,"unit":6,"zoom":16.},
	{"origin":Vector2(1530,404),"start":63,"unit":7,"zoom":11.},
]

func check(ok:bool,why:String):
	checks+=1
	if ok: return
	failures+=1
	if failures<8: printerr("FAIL ",why)

func key(pressed:bool):
	var e:=InputEventKey.new()
	e.keycode=KEY_C
	e.pressed=pressed
	ui._input(e)

func _init():
	call_deferred("run")

func capture(tag:String):
	ui.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	check(image.get_width()==1440 and image.get_height()==900,"viewport")
	check(image.save_png(folder+tag+".png")==OK,"capture")
	saved[tag]=ui.frame.tick

func watch(f:Dictionary,j:int,tag:String):
	if saved.has(tag): return
	var mark:Vector4=f.site_marks[j]
	var dest:=Vector2(mark.x,mark.y)
	ui.cursor=Vector2(-50,-50)
	key(false)
	ui.frame=f
	ui.field.center=ui.field.project(f.pos[j].lerp(dest,.3))
	ui.field.scale_factor=16. if f.members[j]<0 else 21.
	ui.field.reframe()
	ui.refresh()
	await process_frame
	for i in ui.field.hover_count:
		if ui.field.hover_ids[i]!=j: continue
		ui.cursor=ui.field.hover_pixel(i)
		if ui.field.person_at(ui.cursor)!=j: continue
		key(true)
		check(ui.inspect_actions,"C enables coordination")
		check(Rect2(20,76,1200,617).has_point(ui.field.screen(dest)),"marker in bounds")
		await capture(tag)
		key(false)
		ui.cursor=Vector2(-50,-50)
		return

func run():
	var sample:=1 if "--site-at" in OS.get_cmdline_user_args() else (2 if "--site-mobile" in OS.get_cmdline_user_args() else 0)
	ui=Main.new(Main.Layout.POSITION,sample)
	ui.position_case=VIEW_CASES[sample]
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	var sim:=ui.session
	sim.finish()
	var b:=sim._battle
	var args:=OS.get_cmdline_user_args()
	var current:Dictionary=ui.position_case
	folder+=["armor/","infantry/","mobile/"][sample]
	DirAccess.make_dir_recursive_absolute(folder)
	check(ui.live and ui.paused and b.time==current.start,"ready and paused")
	if "--world3d" in args: check(ui.field.volume!=null,"3D renderer active")
	ui.message=""
	ui.interp=1.
	ui.cursor=Vector2(-50,-50)
	for i in 50:
		await process_frame
		if not ui.field.levels.is_processing() and i>=5: break
	key(true)
	var prominent:=false
	for j in ui.frame.site_marks:
		if ui.frame.squads[j]==current.unit:
			var mark:Vector4=ui.frame.site_marks[j]
			prominent=Rect2(320,130,620,505).has_point(ui.field.screen(Vector2(mark.x,mark.y)))
	check(prominent,"opening position prominently in frame")
	await capture("opening")
	key(false)
	var seen:=0
	var enemies:=0
	var contacts:=0
	for step in 109:
		if step: b.step()
		var f:=sim._snapshot(true)
		var own:={}
		for u in b.living:
			if not u.team: own[u.id]=u
			elif u.fire_site: enemies+=1
		for j in f.site_marks:
			var id:int=f.squads[j]
			check(own.has(id),"no opposing intent exposed")
			if not own.has(id): continue
			var u=own[id]
			var site=u.fire_site
			check(site and site.member==f.members[j] and site.slot==f.site_slots[j],"correct vehicle or individual mount")
			var mark:Vector4=f.site_marks[j]
			check(Vector2(mark.x,mark.y)==site.point and f.states[j]==0,"actual waypoint")
			var k:int=b.tactics.positions.role(u,u.model.weapons[site.slot])
			var tag:String="mobile" if not site.stop else ["mg","at","carrier","tank","scout"][k]
			if site.arrived>=0: tag="ready"
			scenes[tag]=true
			if mark.w>0:
				contacts+=1
				check(Readout.pending(f,j)=="待稳","pending only the reserved shot")
			if not f.braking.has(j):
				check(Readout.state(f,j,Vector4.ZERO)==["","移射","选位","稳瞄"][int(mark.z)],"readout maps to actual movement")
			seen+=1
			if not saved.has(tag): await watch(f,j,tag)
		for j in f.squads.size():
			if not own.has(f.squads[j]): continue
			var u=own[f.squads[j]]
			var site=u.fire_site
			if not site or site.member!=f.members[j]: continue
			if u.state==0 and u.avoid_until<=b.time and not b.groups[u.group].retreat:
				check(f.site_marks.has(j),"all active sites mapped")
		if f.site_marks.size()>0: check(f.site_marks.size()<=own.size(),"one specialist per unit")
	check(seen>0 and saved.size()>=3,"real decisions captured")
	check(not ui.inspect_actions and not sim.busy and ui.pending.is_empty() and ui.selected==[0],"inspection leaves orders untouched")
	print("POSITION VIEW ",b.tactics.positions.run," ",checks," checks ",failures," failures, ",seen," visible rows, ",enemies," hidden rows, ",contacts," reservations, ",saved)
	ui.queue_free()
	await process_frame
	quit(int(failures>0))
