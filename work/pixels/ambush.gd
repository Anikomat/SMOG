extends SceneTree
# Rehearse two formations in different sectors of the ordinary plain.
const Battle=preload("res://sim/battle.gd")
const Drill=preload("res://sim/position_exercise.gd")

var visits:={}
var records:={}
func shot(_b,u,_v,slot:int,member:int,_retention:float,_chance:float,_hit:bool):
	if u.team or not u.fire_site or not visits.has(u.id): return
	var intent=u.fire_site
	if intent!=visits[u.id] or intent.slot!=slot or intent.member!=member: return
	var p:Vector2=u.pos if member<0 else u.people.pos[member]
	if p.distance_to(intent.point)<1.6: records[u.id][6]=1

func _init():
	var args:=OS.get_cmdline_user_args()
	for n in range(int(args[0]),int(args[1]),4):
		var b:=Battle.new(74219)
		var ai=b.tactics.positions
		if args.size()>2:
			if not ai.load_model(args[2]):
				quit(2)
				return
			ai.enabled=[true,true]
		var block:=n/169
		var region:Vector2=[Vector2(1305,467),Vector2(740,1130),Vector2(1250,512),Vector2(1305,467)][block]+Vector2(n%13-6,(n%169)/13-6)*[1.,1.5,1.,5.5][block]
		visits.clear()
		records.clear()
		b.weapons.recorder=self
		Drill.setup(b,0,region)
		var moment:=[]
		var points:=0
		var valid:=true
		for u in b.living:
			if b.map.tiles[b.map.index(u.pos)] in [5,6]: valid=false
		if not valid: continue
		var wet:=0
		for i in 105:
			b.step()
			for u in b.living:
				if u.team: continue
				if b.map.tiles[b.map.index(u.pos)]==5: wet+=1
				if visits.has(u.id):
					var former=visits[u.id]
					var reach:Vector2=u.pos if former.member<0 else u.people.pos[former.member]
					if former.arrived>=0 or reach.distance_to(former.point)<=1.6: records[u.id][5]=1
					if former==u.fire_site: continue
					visits.erase(u.id)
				if not u.fire_site: continue
				var site=u.fire_site
				visits[u.id]=site
				var p:Vector2=u.pos if site.member<0 else u.people.pos[site.member]
				var kind:int=ai.role(u,u.model.weapons[site.slot])
				var d:=roundi(p.distance_to(site.point))
				records[u.id]=[i+1,u.id,kind,d,int(site.stop),0,0,roundi(p.x),roundi(p.y),site.slot,site.member,u.model.name]
				moment.append(records[u.id])
		for entry in moment:
			if entry[3]<1 or entry[5]==0: continue
			points+=[1,6,3,4,2][entry[2]]+(1-entry[4])*3+entry[6]*4
		if wet: points-=15
		print("REGION ",JSON.stringify([points,n,region.x,region.y,ai.orders[0],ai.rolling[0],moment]))
	quit()
