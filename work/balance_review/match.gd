extends SceneTree
## One deterministic, unrendered skirmish per invocation. No changes to the live rules.
const Battle = preload("res://sim/battle.gd")

func _init():
	var args:=OS.get_cmdline_user_args()
	var id:=args[0] if args.size() else "moscow"
	var cfg:=Battle.Maps.load_map(Battle.Maps.folder(id),true,false)
	if cfg.get("map_id","")!=id:
		printerr("Unknown battlefield ",id)
		quit(1)
		return
	var run_seed:=int(args[1]) if args.size()>1 else int(cfg.seed)
	var b:=Battle.new(run_seed,cfg)
	b.pilot=[true,true]
	var result:={"map":id,"seed":run_seed,"target":b.victory_target,"masks":Array(b.point_masks),
		"first_point":-1,"defcon":{},"samples":[],"nukes":[],"peak":0,"heat_full_ticks":0}
	var cap:=b.time_limit+3000
	while b.winner<0 and b.time<cap:
		var before:=b.escalation.level
		if b.heat>=.99: result.heat_full_ticks+=1
		b.step()
		var t:=b.time*Battle.DT
		if before!=b.escalation.level:
			result.defcon[str(b.escalation.level)]=[t,b.scores.duplicate()]
		if result.first_point<0 and b.scores.max()>0: result.first_point=t
		result.peak=maxi(result.peak,b.living.size())
		for n in b.support.nukes:
			if n.impact==b.time: result.nukes.append([t,n.team,n.disabled])
		if b.time%300==0 or b.winner>=0:
			var sample:=[t,b.scores.duplicate(),b.living.size(),snappedf(b.heat,.01),b.point_masks.count(0)]
			result.samples.append(sample)
			print(id," ",sample)
	result.merge({"seconds":b.time*Battle.DT,"winner":b.winner,"scores":b.scores,"deathmatch_tick":b.deathmatch_at,
		"land":b.land_paid,"replacement":b.replacements_paid,"air":[b.air.stats[0].spent,b.air.stats[1].spent],
		"cash":[roundi(b.money[0]),roundi(b.money[1])],"native":Battle.Compute.enabled})
	print("RESULT ",JSON.stringify(result))
	quit()
