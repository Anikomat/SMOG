extends SceneTree

# Verify policy comparisons by constructing independent test sessions.
# Nothing in this file is reachable from the game's keyboard or map picker.
const Main=preload("res://tests/fixtures/field_view.gd")
const Positions=preload("res://tests/fixtures/position.gd")
var failures:=0
var checks:=0

func check(ok:bool,message:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",message)

func _init():
	Engine.max_fps=120
	call_deferred("run")

func run():
	for i in Positions.VIEW_CASES.size():
		var row:Dictionary=Positions.VIEW_CASES[i]
		var marks:Dictionary
		var center:Vector2
		for variant in 3:
			var compare:=variant==1
			var ui:=Main.new(Main.Layout.POSITION,i,compare)
			ui.position_case=row
			ui.world_3d=true
			root.add_child(ui)
			for j in 4: await process_frame
			check(ui.paused and ui.frame.tick==row.start,"expected position")
			check(ui.field.volume!=null,"3D renderer")
			check(ui.selected==[0] and ui.pending.is_empty(),"fresh player control")
			check(ui.session._battle.tactics.positions.enabled==[not compare,true],"only blue policy switched")
			check(ui.session._battle.tactics.fire_pace.enabled==[true,true],"fire policy kept")
			check(ui.frame.site_marks.is_empty()==compare,"active position marks")
			if not compare:
				var u=Positions.actor(ui.session._battle,row.unit)
				check(u and u.fire_site and (u.fire_site.member>=0)==(i==1) and u.fire_site.stop==(i!=2),"featured shooter and firing posture")
			if not variant:
				marks=ui.frame.site_marks.duplicate()
				center=ui.field.center
			else:
				check(ui.field.center.is_equal_approx(center),"same camera")
				if not compare: check(marks==ui.frame.site_marks,"repeatable choices")
			for code in [KEY_F4,KEY_F5]:
				var key:=InputEventKey.new()
				key.keycode=code
				key.pressed=true
				ui._input(key)
				await process_frame
			check(ui.paused and ui.frame.tick==row.start and ui.session._battle.tactics.positions.enabled==[not compare,true],"function keys do not modify the battle")
			if not compare:
				ui.act("pause")
				for j in 500:
					await process_frame
					if ui.frame.tick>row.start: break
				check(ui.frame.tick>row.start,"worker advances")
				ui.act("pause")
			var previous:WeakRef=weakref(ui)
			ui.queue_free()
			await process_frame
			await process_frame
			check(previous.get_ref()==null,"worker and field released")
	print("POSITION SWITCH ",checks," checks ",failures," failures")
	quit(int(failures>0))
