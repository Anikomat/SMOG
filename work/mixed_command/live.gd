extends SceneTree
## Both AI commanders, authored maps and normal resources, no forced orders.
const B=preload("res://sim/battle.gd")
# Observe the event which removed the last living member. An earlier
# ride alone cannot say whether the crew died in transit or later on.
class DamageBook extends "res://sim/weapons.gd":
	func damage(b,v,w:Dictionary,attacker=null,point:=Vector2.INF,factor:=1.,seat:=-1,muzzle:=Vector2.INF,responsible:=-1):
		var foot:bool=v.people.foot and v.model.id!=7 and v.people.alive>0
		var aboard:bool=foot and (v.embarked() or v.riding_car())
		super.damage(b,v,w,attacker,point,factor,seat,muzzle,responsible)
		if foot and v.people.alive==0:
			var kind:String=w.get("kind","unknown")
			var state:="bailout" if kind=="bailout" else ("aboard" if aboard else ("after" if recorder.mounted.has(v.id) else "never"))
			var origin:String=w.get("support","")
			if origin.is_empty():
				origin=str(attacker.model.id) if attacker else ("air" if w.get("air_payload",false) else "area")
			recorder.final_loss[v.id]=[state,kind,not w.get("indirect",false),origin]

class Ledger:
	var final_loss:={}
	var pending:={}
	var stationary_ticks:=0
	var stationary:={}
	var longest:={}
	var seen:={}
	var rifle:={}
	var other:={}
	var first:={}
	var fire:={}
	var hit:={}
	var loss:={}
	var mounted:={}
	var silent:={}
	var moved:={}
	var activities:={}
	var overmatched:={}
	var damaged:={}
	var soft:={}
	var against_armor:={}
	var near:={}
	var tank:={}
	var harm:=0
	var escorted:={}
	func register(u):
		if not u.people.foot or seen.has(u.id): return
		seen[u.id]=u
		if u.model.id==7: other[u.id]=1
		else: rifle[u.id]=1
	func shot(b,u,v,slot,person,_retained,_chance,success):
		register(u)
		register(v)
		if person>=0:
			fire[u.id]=1
			if not first.has(u.id): first[u.id]=b.time
			if success: hit[u.id]=1
			if v.people.foot: soft[u.id]=1
			if u.model.weapons[slot].anti_tank and not v.people.foot: against_armor[u.id]=1
		if u.role==2: tank[u.id]=1
		if v.people.foot and not (v.embarked() or v.riding_car()) and not fire.has(v.id):
			near[v.id]=1
			if success:
				harm+=1
				damaged[v.id]=1
				if v.pos.distance_to(u.pos)>v.model.directRange:
					overmatched[v.id]=1
					if rifle.has(v.id):
						var prior=pending.get(v.id,[null,null,0,0])
						pending[v.id]=[v,u,b.time+15,prior[3]]
	func sample(b):
		# From a confirmed out-of-range hit, count up to three seconds of
		# outdoor stationary exposure before any reply. A new hit renews it.
		for id in pending.keys():
			var row=pending[id]
			var unit=row[0]
			var source=row[1]
			if b.time>=row[2] or fire.has(id) or unit.hp<=0. or source.hp<=0. or unit.embarked() or unit.riding_car() or unit.garrison>=0:
				pending.erase(id)
				continue
			if unit.moving or unit.prone or source.pos.distance_to(unit.pos)<=unit.model.directRange:
				row[3]=0
				continue
			stationary_ticks+=1
			stationary[id]=1
			row[3]+=1
			longest[id]=maxi(longest.get(id,0),row[3])
		for u in b.living:
			var task=u.get("engagement")
			if task:
				var key=str(task.mode)
				activities[key]=1+activities.get(key,0)
				if not u.people.foot: escorted[u.id]=1
			if not u.people.foot: continue
			register(u)
			if u.embarked() or u.riding_car(): mounted[u.id]=1
			if b.groups[u.group].mode==b.ADVANCE: moved[u.id]=1
	func result():
		for u in seen.values():
			if u.people.alive==0:
				loss[u.id]=1
				if not fire.has(u.id): silent[u.id]=1
		var detail:={}
		for column in ["rifle","other","mounted","near","moved","damaged","overmatched","fire","hit","soft","against_armor","loss","silent","tank","escorted"]:
			var pool:Dictionary=get(column)
			detail[column]=pool.size()
			detail["ordinary_"+column]=pool.keys().filter(func(id):return rifle.has(id)).size()
		var reasons:={"aboard":0,"bailout":0,"after":0,"never":0,"unknown":0}
		var weapons:={}
		var direct_after:=0
		for id in silent:
			if not rifle.has(id): continue
			var cause=final_loss.get(id,["unknown","unknown",false])
			reasons[cause[0]]+=1
			weapons[cause[1]]=weapons.get(cause[1],0)+1
			if cause[0]=="after" and cause[2]: direct_after+=1
		detail.loss_state=reasons
		detail.loss_kind=weapons
		detail.loss_direct_after=direct_after
		detail.outside_stationary=stationary.size()
		detail.outside_ticks=stationary_ticks
		detail.outside_1s=longest.values().filter(func(n):return n>=5).size()
		detail.outside_3s=longest.values().filter(func(n):return n>=15).size()
		detail.initial=seen.size()
		detail.harm=harm
		detail.activities=activities
		return detail

func ledger():
	return Ledger.new()

var collection_lease:=preload("lease.gd").new()

func configure(_b):
	pass

func _init():
	var args:=OS.get_cmdline_user_args()
	for key in args[0].split(","):
		var config:=B.Maps.load_map(B.Maps.folder(key),true,false)
		assert(config.map_id==key)
		for spec in args[1].split(","):
			if not collection_lease.active(): quit(1);return
			var seed_id:=int(spec) if int(spec)>0 else int(config.seed)
			run_match(key,config,seed_id,int(args[2]),int(args[3]) if args.size()>3 else 0)
	quit(1 if collection_lease.stopped else 0)

func run_match(key:String,config:Dictionary,seed_id:int,limit:int,cut:int):
	var b=B.new(seed_id,config)
	b.weapons=DamageBook.new(b.map.extent)
	b.pilot=[true,true]
	configure(b)
	var c=ledger()
	b.weapons.recorder=c
	var peak:=0
	var started:=Time.get_ticks_msec()
	while b.time<limit and b.winner<0:
		if not collection_lease.active(): return
		b.step()
		c.sample(b)
		peak=maxi(peak,b.living.size())
		if b.winner<0 and b.time==cut and b.time<limit and c.has_method("checkpoint"):
			var snapshot=c.checkpoint()
			snapshot.merge({"map":key,"seed":seed_id,"time":b.time,"scores":b.scores,"peak":peak,"ms":Time.get_ticks_msec()-started,"winner":b.winner,"deathmatch":b.deathmatch_at})
			print("T",b.time," ",JSON.stringify(snapshot))
	var result=c.result()
	result.merge({"map":key,"seed":seed_id,"time":b.time,"scores":b.scores,"peak":peak,"ms":Time.get_ticks_msec()-started,"winner":b.winner,"deathmatch":b.deathmatch_at})
	print("DATA ",JSON.stringify(result))
