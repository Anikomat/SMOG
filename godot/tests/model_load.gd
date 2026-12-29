extends SceneTree

# Fixed snapshots isolate the render path from AI and physics. Keep a single
# MultiMesh with a large near-camera crowd and measure the cost of presenting it.
const Session=preload("res://sim/session.gd")
const Field=preload("res://view/field.gd")
var field:=Field.new()

func _init():
	call_deferred("run")

func run():
	root.add_child(field)
	var s:=Session.new()
	var b:=s._battle
	field.setup(b.map)
	field.center=b.map.project(Vector2(834,755))
	field.scale_factor=3.6
	field.reframe()
	var types:=[0,0,0,6,7,1,2,3,4,5,8,9,10,11,12,13,14,15,16,17]
	for i in 1000:
		var g:=b.groups[i%2]
		var at:=Vector2(30+(i%40)*30,64+(i/40)*30)
		var u:=b.spawn(g,types[(i/2)%types.size()],field.world(at))
		u.seen=1000
		g.size+=1
		u.prev=u.pos-Vector2(.66,-.2)
		u.orient(1)
		if u.people.foot:
			for j in u.people.alive:
				u.people.prev[j]=u.people.pos[j]-Vector2(.5,-.4)
	b.time=1
	var snapshot:=s._snapshot(false)
	var nodes:=field.get_child_count()
	for zoom in [3.6,7.5,14.]:
		field.scale_factor=zoom
		field.reframe()
		field.present(snapshot,0.)
		for i in 150:
			if not field.levels.is_processing(): break
			await process_frame
		var costs:=[]
		var periods:=[]
		var last:=Time.get_ticks_usec()
		for frame in 110:
			var start:=Time.get_ticks_usec()
			field.present(snapshot,(frame%10)*.1)
			var cost:=Time.get_ticks_usec()-start
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			if frame>=20:
				costs.append(cost*.001)
				periods.append((now-last)*.001)
			last=now
		costs.sort()
		periods.sort()
		print("ZOOM %.1f candidates %d visible %d present ms p50 %.3f p95 %.3f frame interval ms p50 %.3f p95 %.3f"%[zoom,snapshot.pos.size(),field.visible_count,costs[45],costs[85],periods[45],periods[85]])
		if field.get_child_count()!=nodes or field.mesh.visible_instance_count!=field.visible_count or field.visible_count==0:
			printerr("Unexpected render node or instance count")
			quit(1)
			return
	quit()
