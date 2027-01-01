extends SceneTree
## Start with empty rosters. Let both commanders purchase, reinforce and
## request support under the actual map rules. No scripted strikes.
const Battle=preload("res://sim/battle.gd")
const Ledger=preload("res://tests/frontage_score.gd")

# Keep expensive attribution in the offline evaluator. Count only HP
# transitions during the actual shell callback, not subsequent transport
# cleanup or other combat that happened in the same simulation step.
class BatteryAudit extends Battle.Support.Artillery:
	var impacts:=0
	var destroyed:=[0,0]

	func step(b):
		if due<0 or landed==ROUNDS or ticks[landed]>b.time:
			super.step(b)
			return
		var before:=landed
		var targets:=[]
		for u:Battle.Squad in b.living:
			if u.hp>0.: targets.append(u)
		super.step(b)
		impacts+=landed-before
		for u:Battle.Squad in targets:
			if u.hp<=0.: destroyed[u.team]+=1

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.size()<5:
		printerr("Expected map, seed (-1 for authored seed), mode, cap in ticks, result path")
		quit(2)
		return
	var cfg:=Battle.Maps.load_map(Battle.Maps.folder(args[0]),true,false)
	var mode:=args[2]
	if cfg.get("map_id","")!=args[0] or mode not in ["prior","current","blue","red","allies"]:
		quit(2)
		return
	var key:=int(args[1]) if int(args[1])>=0 else int(cfg.seed)
	var b:=Battle.new(key,cfg)
	if mode=="allies": b.configure_versus(true)
	b.pilot=[true,true]
	# Production shares the command network. Give each side its own
	# instance here so a unilateral planning switch never reaches its rival.
	var saved=JSON.parse_string(FileAccess.get_file_as_string("res://assets/validated_ai.json"))
	for side in 2:
		var policy:=Battle.Tactics.Commander.new()
		if not policy.load_layers(saved.mission):
			quit(2)
			return
		policy.coordinate=mode=="current" or mode=="allies" or mode==["blue","red"][side]
		b.tactics.commanders[side]=policy
	var cap:=int(args[3])
	var r:={"map":args[0],"seed":key,"mode":mode,"target":b.victory_target,
		"first":-1,"starting_cash":b.starting_cash,"masks":Array(b.point_masks),"extent":b.map.extent,
		"samples":[],"peak":0,"peak_parked":0,"first_alarm":-1,"strikes":[],"barrages":[0,0],
		"blizzards":[0,0],"seized":[0,0],"lost_to_strikes":[0,0],"openings":[0,0],
		"shells":[0,0],"lost_to_shells":[0,0],"first_capture":[-1,-1],"paid_captures":[0,0],
		"initial_owners":Array(b.owner),"control_events":[]}
	var ledger:=Ledger.new()
	var prev:=b.owner.duplicate()
	var initial_masks:=b.point_masks.duplicate()
	var threatened:=[0,0]
	var captured_time:=[0,0]
	var paid_time:=[0,0]
	var channels:=[b.support]
	if b.ally_support: channels.append(b.ally_support)
	for channel in channels:
		for team in 2:
			var gun:=BatteryAudit.new(team)
			gun.allied_ai=channel.allied_ai
			channel.batteries[team]=gun
	while b.winner<0 and b.time<cap:
		b.step()
		r.peak=maxi(r.peak,b.living.size())
		if r.first<0 and b.scores.max()>0: r.first=b.time
		for channel in channels:
			for team in 2:
				var n=channel.nukes[team]
				if r.first_alarm<0 and n.ready(b): r.first_alarm=b.time
				if n.impact==b.time:
					r.strikes.append([b.time,team,n.disabled,n.impact_losses.duplicate(),channel.allied_ai])
					for t in 2: r.lost_to_strikes[t]+=n.impact_losses[t]
				if channel.batteries[team].impact==b.time: r.barrages[team]+=1
				if channel.blizzards[team].impact==b.time: r.blizzards[team]+=1
		if b.time%5==0:
			ledger.sample(b)
			var parked:=0
			for g in b.groups: parked+=g.parked.size()
			r.peak_parked=maxi(r.peak_parked,parked)
			for i in b.points.size():
				if b.deathmatch or not b.point_masks[i]: continue
				for side in 2:
					if initial_masks[i]&(side+1):
						captured_time[side]+=1
						if b.owner[i]==side and not (b.presence[i]&(2-side)):
							paid_time[side]+=1
					if b.owner[i]==side and b.presence[i]==3: threatened[side]+=1
				if b.owner[i]>=0 and b.owner[i]!=prev[i]:
					r.seized[b.owner[i]]+=1
					if prev[i]<0: r.openings[b.owner[i]]+=1
					if b.scoring_point(b.owner[i],i):
						r.paid_captures[b.owner[i]]+=1
						if r.first_capture[b.owner[i]]<0: r.first_capture[b.owner[i]]=b.time
					r.control_events.append([b.time,i,prev[i],b.owner[i]])
					prev[i]=b.owner[i]
		if b.time%300==0 or b.winner>=0:
			var entry:=[b.time,b.scores.duplicate(),b.living.size(),b.point_masks.count(0)]
			print("FIELD ",args[0]," ",mode," ",entry)
			r.samples.append(entry)
	for channel in channels:
		for gun:BatteryAudit in channel.batteries:
			r.shells[gun.team]+=gun.impacts
			for side in 2: r.lost_to_shells[side]+=gun.destroyed[side]
	r.merge({"ticks":b.time,"winner":b.winner,"scores":b.scores,"deathmatch_tick":b.deathmatch_at,
		"land":b.land_paid,"replacement":b.replacements_paid,"air":[b.air.stats[0].spent,b.air.stats[1].spent],
		"risk":ledger.results(),"calls":[b.tactics.commanders[0].calls[0],b.tactics.commanders[1].calls[1]],
		"native":b.map.native,"casualties":[0,0],"lost_value":[0.,0.],"air_lost":[0,0],"air_refills":[0,0],
		"paid_flag_seconds":paid_time,"possible_flag_seconds":captured_time,"contested_seconds":threatened,
		"land_by_team":[0,0],"replacements_by_team":[0,0],"survivors":[]})
	for g in b.groups:
		r.casualties[g.team]+=g.casualties
		r.lost_value[g.team]+=g.lost_value
	for account in b.land_paid.size():
		r.land_by_team[account%2]+=b.land_paid[account]
		r.replacements_by_team[account%2]+=b.replacements_paid[account]
	for side in 2:
		r.air_lost[side]=b.air.stats[side].lost
		r.air_refills[side]=b.air.stats[side].refill_paid
		r.survivors.append(b.Deathmatch.survivors(b,side))
	var f:=FileAccess.open(args[4],FileAccess.WRITE)
	if not f:
		quit(3)
		return
	f.store_string(JSON.stringify(r))
	f.close()
	quit()
