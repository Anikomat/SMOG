extends "collection.gd"
## Full matches with the production models. "hold" disables only the
## automatic disband decision and leaves the same planner/strength weights.
const B=preload("res://sim/battle.gd")
const Maps=B.Maps

class Audit extends "res://sim/demobilization.gd":
	var events:={}
	var enabled:=true
	func review(b,account:int):
		if enabled: super.review(b,account)
	func start(b,g:Group) -> bool:
		var cost:=0
		for h in b.groups:
			if h.account==g.account and h.alive and h.replenish: cost+=b.Reinforcements.debt(b,h)
		events[g.id]={"id":g.id,"side":g.account,"tick":b.time,"count":g.units.size(),"slots":g.size,
			"credit":0,"backlog":b.Reinforcements.debt(b,g),"gap":floori(cost-budget(b,g.account)),
			"grace":b.time-g.short_since,"estimate":estimate(g),"next_buy":-1,"done":-1,"priority":g.priority}
		return super.start(b,g)

func run_job(a:PackedStringArray):
	var seed_id:=int(a[1])
	var b:=B.new(seed_id,Maps.load_map(Maps.folder(a[0]),true,false))
	var audit:=Audit.new()
	audit.enabled=a[2]=="auto"
	b.demobilization=audit
	b.set_starting_cash(int(a[3]))
	b.income=float(a[4])
	b.time_limit=int(a[5])*300
	b.pilot=[true,true]
	var sample:=[0,0]
	var burden:=[0.,0.]
	var weak:=[0,0]
	var max_debt:=[0,0]
	var sub_half:=[0,0]
	var best:=[0,0]
	var start_ms:=Time.get_ticks_msec()
	while b.winner<0 and b.time<b.time_limit+1500:
		if not collection_lease.active(): return
		var land:=b.land_paid.duplicate() if b.time%20==0 else []
		b.step()
		if b.time%20==1:
			for event in audit.events.values():
				var side:int=event.side
				if event.next_buy<0 and b.land_paid[side]>land[side]: event.next_buy=b.time-event.tick
		if b.time%5==0:
			for event in audit.events.values():
				var g=b.groups[event.id]
				event.credit=g.refund_total
				if event.done<0 and not g.alive: event.done=b.time-event.tick
			for side in 2:
				var debt:=0
				var small:=0
				var alive:=0
				for g in b.groups:
					if g.account!=side or not g.alive or not g.size or g.disbanding: continue
					alive+=1
					debt+=b.Reinforcements.debt(b,g)
					if g.funded_ratio()<.5: small+=1
				best[side]=maxi(alive,best[side])
				max_debt[side]=maxi(debt,max_debt[side])
				burden[side]+=maxf(0.,debt-audit.budget(b,side))
				sub_half[side]+=small
				if small: weak[side]+=1
				sample[side]+=1
		if b.time%1500==0: print("tick ",b.time," vp ",b.scores," cuts ",audit.decisions," peak debt ",max_debt)
	for i in 2: burden[i]=roundi(burden[i]/maxi(1,sample[i]))
	var out:={"map":a[0],"seed":seed_id,"mode":a[2],"start":int(a[3]),"income":float(a[4]),"limit":b.time_limit,"tick":b.time,
		"winner":b.winner,"vp":b.scores,"weak_seconds":weak,"weak_group_seconds":sub_half,"mean_gap":burden,
		"peak_groups":best,"peak_debt":max_debt,"purchases":b.land_paid,"replacements":b.replacements_paid,
		"credited":audit.returned,"complete":audit.completed,"cuts":audit.events.values(),"ms":Time.get_ticks_msec()-start_ms}
	print("DATA ",JSON.stringify(out))
