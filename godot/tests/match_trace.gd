extends SceneTree
# Run the same fixed orders against both revisions. Hash ordered numeric rows
# only, excluding elapsed wall time, object addresses and rendering caches.
const Session=preload("res://sim/session.gd")
const Maps=Session.Battle.Maps

func sample(b) -> Array:
	var rows:=[]
	for g in b.groups:
		rows.append([g.id,g.mode,g.order_id,g.roster,g.queue,g.losses,g.staged,g.waves,g.priority,g.tempo])
	var units:=[]
	for u in b.living:
		units.append([u.id,u.group,u.slot,u.model.sku,u.pos,u.hp,u.state,u.people.alive])
	var support:=[]
	for side in 2:
		var n=b.support.nukes[side]
		var a=b.support.batteries[side]
		var w=b.support.blizzards[side]
		support.append([n.target,n.due,n.impact,n.launches,a.target,a.due,w.target,w.due,b.support.stand_until[side]])
	return [b.time,b.winner,b.scores.duplicate(),b.escalation.level,b.living.size(),hash([b.owner,b.point_masks,b.money,b.replacements_paid,b.rng.state,rows,units,b.deathmatch_at,b.map.craters,support])]

func _init():
	var s:=Session.new(Maps.load_map(Maps.folder("freight")))
	var b=s._battle
	b.pilot=[true,true]
	var args:=OS.get_cmdline_user_args()
	var previous:=5
	var checkpoints:=[]
	for tick in 12000:
		b.step()
		if previous!=b.escalation.level:
			previous=b.escalation.level
			if previous==1 and "--observe" not in args: s._apply(["nuclear",b.points[0]])
			checkpoints.append(sample(b))
		if b.time%250==0 or b.winner>=0:
			checkpoints.append(sample(b))
		if b.winner>=0: break
	for row in checkpoints: print("TRACE ",row)
	print("MATCH TRACE ",hash(checkpoints)," final ",checkpoints[-1])
	var expected:=3368811010 if "--observe" in args else 1945236603
	if hash(checkpoints)!=expected:
		printerr("FAIL trace differs from Godot 4.5.1 reference ",expected)
	quit(int(b.winner<0 or hash(checkpoints)!=expected))
