extends SceneTree
## Exercise the path storage, predicted retry order and a wave leaving the
## staging area without a fresh order. Run with the native accelerator.
const Profile=preload("res://tests/sim_profile.gd")
const Battle=Profile.Battle
const Routes=Battle.Terrain.Routes
var checks:=0
var errors:=0

func check(ok:bool,label:String):
	checks+=1
	if ok: return
	errors+=1
	if errors<8: printerr("FAIL ",label)

func deferred():
	var line:=AStar2D.new()
	var n:=Routes.MAX_SPARE_POINTS+2
	for i in n:
		line.add_point(i,Vector2(10*i,0))
		if i: line.connect_points(i-1,i)
	var field:=Routes.new(line,n)
	for i in Routes.MAX_SPARES+1: field.dispatch(i,i+200)
	field.dispatch(0,n-1)
	field.finish()
	check(field.pending.is_empty() and field.used==0,"unused predictions joined without consumption")
	check(field._spare.size()==Routes.MAX_SPARES,"bounded reserve")
	check(not field._spare.has(Vector2i(0,200)) and not field._spare.has(Vector2i(0,n-1)),"oldest and oversized chains dropped")
	var launches:=field.launched
	field.dispatch(1,201)
	field.dispatch(1,201)
	check(field.launched==launches and field.pending.size()==1,"one retry reservation without another job")
	check(field.get_path(1,201,line)==line.get_point_path(1,201),"delayed retry")
	check(field.get_path(2,202,line)==line.get_point_path(2,202),"delayed unannounced request")
	check(field.used==2 and field.used_later==2,"one charge per consumed prediction")
	# Leave both a real worker and a reserved result pending at revision.
	field.dispatch(3,203)
	field.dispatch(0,403)
	line.disconnect_points(95,96)
	field.refresh(line,PackedInt32Array([95,96]))
	check(field.pending.is_empty() and field._spare.is_empty(),"revision discards all old chains")
	for i in Routes.MAX_SPARES:
		check(field.get_path(i,i+200,line).is_empty(),"stale route after edit %d"%i)
	line.connect_points(95,96)
	field.refresh(line,PackedInt32Array([95,96]))
	check(field.path(0,n-1)==line.get_point_path(0,n-1),"repaired long chain crosses page boundaries")

func wave():
	var cfg:=Profile.Maps.load_map(Profile.Maps.folder("four_lakes"),true,false)
	var b:=Battle.new(1729,cfg)
	var g:=b.groups[0]
	b.parallel=true
	b.pilot=[false,false]
	b.tactics=null
	b.time=81
	for i in 8:
		g.roster.append(0)
		g.size+=1
		var u:=b.spawn(g,0,Vector2(100,500+40*i))
		u.staging=true
		g.staged+=1
	g.wave_started=0
	b.issue(g,Battle.MOVE,PackedVector2Array([Vector2(720,620)]))
	b.map.budget=Battle.Terrain.ROUTES_PER_STEP
	b._prime_routes()
	var graph:=b.map.swim_graph if g.units[0].swim else b.map.dry_graph
	check(graph.pending.is_empty(),"no anticipation before release")
	b.advance()
	graph.finish()
	check(g.last_wave==b.time and graph.used>=3,"released wave consumed predictions")
	check(b.map.budget+b.map.searches==Battle.Terrain.ROUTES_PER_STEP,"only real searches spent budget")

func _init():
	if not Battle.Compute.enabled:
		printerr("Native route tests need SmogKernel")
		quit(1)
		return
	deferred()
	wave()
	print("ROUTE PREFETCH checks ",checks," failures ",errors)
	quit(int(errors>0))
