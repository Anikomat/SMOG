extends SceneTree
# Inspect actual orders, snapshots and UI together.
const Main=preload("res://tests/fixtures/field_view.gd")
const Readout=Main.FireReadout
const S=Main.Battle.Stability
var ui:Main
var failures:=0
var total:=0
var saved:=false
var folder:=ProjectSettings.globalize_path("res://../work/gunnery/render/")

func _init():
	call_deferred("run")

func check(ok:bool,message:String):
	total+=1
	if ok: return
	failures+=1
	if failures<=8: printerr("FAIL ",message)

func screenshot(tag:String):
	ui.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(folder+tag+".png")==OK,"screen capture")

func run():
	DirAccess.make_dir_recursive_absolute(folder)
	ui=Main.new(Main.Layout.CONTACT)
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	var sim:=ui.session
	sim.finish()
	var b:=sim._battle
	if b.time!=31 or not ui.paused or root.size!=Vector2i(1440,900):
		printerr("Expected 1440x900 and a loaded contact fixture")
		quit(1)
		return
	ui.message=""
	ui.act("tab",1)
	ui.interp=1.
	ui.field.scale_factor=6.5
	ui.field.reframe()
	ui.refresh()
	for i in 80:
		await process_frame
		if not ui.field.levels.is_processing() and i>=4: break
	ui.cursor=ui.Hud.tile(1).get_center()
	await screenshot("tank")
	ui.act("tab",0)
	ui.cursor=ui.Hud.tile(10).get_center()
	await screenshot("bmp")
	ui.cursor=ui.Hud.tile(1).get_center()
	await screenshot("infantry")
	ui.cursor=Vector2(-40,-40)
	var brakes:=0
	var secondary:=0
	var visible:=0
	# Keep all 135 contact ticks. The current opening now produces a vehicle
	# slowdown only. A second live encounter exercises the infantry stop.
	for tick in 180:
		if tick==135:
			ui.queue_free()
			await process_frame
			ui=Main.new(Main.Layout.POSITION)
			root.add_child(ui)
			ui.set_process(false)
			ui.set_process_input(false)
			sim=ui.session
			sim.finish()
			b=sim._battle
			ui.interp=1.
			ui.message=""
			await process_frame
		b.step()
		var f:=sim._snapshot(true)
		var own:={}
		for u in b.living:
			if not u.team: own[u.id]=u
		for id in f.drive: check(own.has(id),"friendly drive only")
		for j in f.braking: check(own.has(f.squads[j]),"friendly brakes only")
		for j in f.pos.size():
			var id:int=f.squads[j]
			if not own.has(id): continue
			var u=own[id]
			var member:int=f.members[j]
			var slot:int=f.equipment[j]%8
			if u.model.weapons.is_empty(): continue
			var motion:=Readout.disturbance(f,j,u.model)
			check(motion.is_equal_approx(S.load_at(u,member)),"snapshot motion")
			if member<0:
				var tracked:bool=u.sight_tick==b.time and u.sight_slot>=0
				check(slot==(u.sight_slot if tracked else 0),"tracked weapon")
				if slot: secondary+=1
				var actual:float=maxf(0,u.cooldown[slot]) if u.can_fire(u.model.weapons[slot]) else -1.
				check(is_equal_approx(f.reloads[j],actual),"reload matches slot")
			else:
				check(slot==u.people.active[member],"active soldier weapon")
			if f.braking.has(j):
				brakes+=1
				var order:Vector4i=u.people.fire_windows[member] if member>=0 else u.fire_window
				check(order.x>=b.time and f.braking[j]==Vector2i(order.y,order.x-b.time) and order.w==slot,"braking state")
				if saved or member<0 or order.y!=Main.Battle.FirePace.STOP: continue
				ui.frame=f
				ui.field.center=ui.field.project(f.pos[j])
				ui.field.scale_factor=12.
				ui.field.reframe()
				ui.refresh()
				await process_frame
				for idx in ui.field.hover_count:
					if ui.field.hover_ids[idx]!=j: continue
					ui.cursor=ui.field.hover_pixel(idx)
					if ui.field.person_at(ui.cursor)!=j: continue
					await screenshot("brake")
					saved=true
					ui.cursor=Vector2(-40,-40)
			visible+=1
	check(brakes>0 and saved,"actual movement decision")
	print("READOUT ",total," checks ",failures," failures, ",visible," samples ",brakes," brake frames, ",secondary," vehicle secondary frames")
	ui.queue_free()
	await process_frame
	quit(int(failures>0))
