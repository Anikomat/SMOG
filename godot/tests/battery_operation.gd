extends SceneTree
## A live two-pilot operation. The observer wraps real game methods and only
## updates its own counters after the original mutation.
const Battle=preload("res://sim/battle.gd")
const Pace=Battle.Pace

class Ledger extends Battle.Weapons:
	var launches:=[0,0]
	var long_range:=[0,0]
	var max_distance:=[0.,0.]
	var contact:=[-1,-1]
	var first:=[-1,-1]
	var hits:=[0,0]
	var losses:=[0.,0.]
	var damage_total:=[0.,0.]
	func barrage(b,u:Squad,w:Dictionary) -> bool:
		var count:=shells.size()
		var active_gun:=super.barrage(b,u,w)
		if shells.size()>count:
			var s:=u.team
			var d:=u.pos.distance_to(shells[-1][1])*Battle.Pace.METRES
			launches[s]+=1
			if d>=2000.: long_range[s]+=1
			max_distance[s]=maxf(d,max_distance[s])
			if first[s]<0: first[s]=b.time
		return active_gun
	func damage(b,v,w:Dictionary,attacker=null,point:=Vector2.INF,factor:=1.0,seat:=-1,muzzle:=Vector2.INF,responsible:=-1):
		var old:float=v.hp
		super.damage(b,v,w,attacker,point,factor,seat,muzzle,responsible)
		if attacker==null or v.hp>=old or attacker.team==v.team: return
		var side:int=attacker.team
		damage_total[side]+=old-v.hp
		if contact[side]<0: contact[side]=b.time
		if attacker.role==4 and w.indirect:
			hits[side]+=1
			losses[side]+=old-v.hp

class Service extends Battle.Rotation:
	var ammo:=[0.,0.]
	var field:=[0.,0.]
	var battery:=[0.,0.]
	var borrowed:=[0.,0.]
	func service(b,g,u,t):
		var before:float=u.ammo+6.*(u.at_rounds+u.man_rounds)
		super.service(b,g,u,t)
		var change:float=u.ammo+6.*(u.at_rounds+u.man_rounds)-before
		ammo[u.team]+=change
		if t: field[u.team]+=change
		if u.role==4: battery[u.team]+=change
		if t and t.group!=u.group: borrowed[u.team]+=change

func _init():
	var args:=OS.get_cmdline_user_args()
	var steps:=int(args[0]) if args.size()>0 else 1500
	var b:=Battle.new(74219,Battle.Maps.load_map(Battle.Maps.folder("moscow"),true,false))
	b.pilot=[true,true]
	var fire:=Ledger.new(b.map.extent)
	b.weapons=fire
	var supply:=Service.new()
	b.rotation=supply
	var plan=b.deployment[0]
	plan.log_actions=true
	if "--base" in args: plan.formation.battery_weight=[0.,0.]
	var purchases:=0
	var arrival:=[-1,-1]
	var reached:=[{},{}]
	var first_gun:=[-1,-1]
	var servicing:={}
	var ordered:=[0,0]
	var points:=[]
	for j in b.points.size():
		if b.owner[j]<0: points.append(b.points[j])
	print("MOSCOW m ",b.map.extent*Pace.METRES," budget ",b.money," pilots ",b.pilot," weights ",plan.formation.battery_weight)
	for tick in steps:
		if b.winner>=0: break
		b.step()
		var line:=[0,0]
		var trucks:=[0,0]
		var guns:=[0,0]
		for u in b.living:
			if u.hp<=0. or u.staging: continue
			var s:=u.team
			if u.role==4:
				guns[s]+=1
				if first_gun[s]<0: first_gun[s]=b.time
				var status:=Vector2i(u.state,u.station)
				if servicing.get(u.id,Vector2i(0,-1))!=status or b.time==steps:
					var station=b.groups[u.group].entry
					if u.station>=0 and supply.trucks.has(u.station): station=supply.trucks[u.station].pos
					print("GUN ",[b.time,s,u.id]," ammo ",u.ammo," state ",u.state," station ",u.station," distance m ",roundi(u.pos.distance_to(station)*Pace.METRES)," linked ",b.front.linked[s][b.front.cell(u.pos)])
					servicing[u.id]=status
				continue
			if u.role==5:
				trucks[s]+=1
				continue
			if u.aerial or u.defence or u.state!=0 or u.isolated: continue
			line[s]+=1
			if reached[s].has(u.id): continue
			for p in points:
				if u.pos.distance_squared_to(p)>250.*250.: continue
				reached[s][u.id]=true
				if arrival[s]<0: arrival[s]=b.time
				break
		while purchases<plan.events.size():
			var e:Array=plan.events[purchases]
			purchases+=1
			var s:int=e[1]
			var n:=0
			for id in b.groups[e[8]].roster.slice(-10):
				if b.data.units[id].k==4: n+=1
			ordered[s]+=n
			print("BUY ",b.time," side ",s," kit ",2*e[4]+e[5]," new guns ",n," active line/truck/gun ",[line[s],trucks[s],guns[s]]," cost/reserve ",[e[6],e[7]])
		if b.time%300==0 or b.time==steps or b.winner>=0:
			print("STEP ",b.time," line ",line," trucks ",trucks," guns ",guns," ordered ",ordered," gun ready ",first_gun," front ",arrival," reached ",[reached[0].size(),reached[1].size()]," scores ",b.scores)
			print("FIRE first damage ",fire.contact," damage ",fire.damage_total," first shell ",fire.first," total ",fire.launches," 2km+ ",fire.long_range," max m ",fire.max_distance," hit events ",fire.hits," gun damage ",fire.losses)
			print("SERVICE returned ",supply.returned_by_team," ammo ",supply.ammo," field ",supply.field," guns ",supply.battery," borrowed ",supply.borrowed," replaced cost ",b.replacements_paid)
	quit(int(purchases==0 or b.map.extent*Pace.METRES!=10000.))
