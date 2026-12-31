extends SceneTree
## Compare every prepared infantry ray, including alternate targets and
## vetoes, against the ordered live search. No ammo is consumed by a probe.
const Profile=preload("res://tests/sim_profile.gd")
const Battle=Profile.Battle
const Maps=Profile.Maps
var errors:=0
var checked:=0
var vetoes:=0
var selected:=0
var retargets:=0

func check(ok:bool,detail:String):
	if not ok:
		if errors<8: printerr("FAIL ",detail)
		errors+=1

func _init():
	var b:=Profile.Session.new(Maps.load_map(Maps.folder("plains"),true,false))._battle
	var gun:=b.weapons
	if not gun.native:
		printerr("Native kernels required")
		quit(1)
		return
	Profile.deploy(b,320)
	var blue:=[]
	var red:=[]
	for u:Battle.Squad in b.living:
		if not u.people.foot: continue
		if u.team==0: blue.append(u)
		else: red.append(u)
		# Pull infantry into rifle range while retaining a dense traffic grid.
		var shift:=Vector2(85. if not u.team else -85.,0.)
		u.pos+=shift
		for j in u.people.pos.size(): u.people.pos[j]+=shift
	b.time=50
	b.traffic.rebuild(b)
	gun.table.aim_rows[1].setup(red,b.map.routing_epoch)
	for i in 256:
		var u:Battle.Squad=blue[i%blue.size()]
		var p:=u.people
		u.moving=i%3!=0
		for j in p.pos.size():
			p.old_face[j]=float((i+11*j)%13-6)*.35
			p.reload_at[2*j]=(3*j+i)%52
			p.reload_at[2*j+1]=(5*j+i)%52
		var ranks:=PackedFloat64Array()
		ranks.resize(21)
		for slot in u.model.weapons.size():
			ranks[1+5*slot]=2
			ranks[2+5*slot]=(i+slot)%red.size()
			ranks[4+5*slot]=(i+slot+11)%red.size()
		u.blocked_tick=-1
		gun.volley=gun.table.volley(b,u,ranks)
		check(gun.volley.size()>=4*p.pos.size() and u.blocked_tick<0,"speculative effects")
		for j in p.pos.size():
			var kit:Array=u.model.kits[j]
			for k in kit.size():
				if p.reload_at[2*j+k]>b.time: continue
				var slot:=int(kit[k])
				var w:Dictionary=u.model.weapons[slot]
				var seed_id:=u.id+j+maxi(1,p.reload_at[2*j+k])
				var first:=Vector2.INF
				for index in 2:
					var v:Battle.Squad=red[int(ranks[2+5*slot+2*index])]
					u.blocked_tick=-1
					var got:=gun.volley_target(b,u,v,w,j,k,index,seed_id)
					var veto:=u.blocked_tick
					u.blocked_tick=-1
					b.traffic.native=false
					var expected:=gun.member_target(b,p.pos[j],v,w,seed_id,0.,p.old_face[j],u.model.hull_step,u,j)
					b.traffic.native=true
					check(got==expected and veto==u.blocked_tick,"volley %s/%s/%s/%s"%[i,j,k,index])
					if not index: first=got
					elif not first.is_finite() and got.is_finite(): retargets+=1
					if got.is_finite(): selected+=1
					if veto>=0: vetoes+=1
					checked+=1
	check(checked>1000 and vetoes>0 and selected>0 and retargets>0,"mixed infantry outcomes")
	print("AIM PARITY checked ",checked," vetoes ",vetoes," selected ",selected," alternate after blocked ",retargets," errors ",errors)
	quit(int(errors>0))
