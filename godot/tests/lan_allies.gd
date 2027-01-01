extends SceneTree
const Session=preload("res://sim/session.gd")
const Commands=Session.Commands
const Arenas=preload("res://tests/arenas.gd")
var failures:=0
var checks:=0

func check(ok:bool,reason:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",reason)

func _init():
	var s:=Session.new(Arenas.arena(90,0))
	var b:=s._battle
	b.versus=true
	b.pilot=[false,false]
	b.set_starting_cash(1800)
	b.configure_versus(true)
	check(b.money==[1800.,1800.,1800.,1800.],"opening")
	for side in 2:
		var g:=b.groups[side+2]
		Commands.apply(b,["buy",g.id,[2]],side)
		Commands.apply(b,["order",[g.id],1,PackedVector2Array([Vector2(35,70)])],side)
		check(not b.own_group(g.id,side) and g.size==0 and g.line.is_empty(),"ally authority")
		Commands.apply(b,["buy",side,[0]],side)
		check(b.money[side]<1800. and b.money[side+2]==1800.,"player funds")
		check(b.buy(g,[2]) and b.money[side+2]<1800.,"ally funds")
	var frame:=s._snapshot(false)
	check(frame.groups.size()==2 and frame.groups[1].ally and frame.groups[0].number==1,"ally visibility")
	check(frame.ledger.land==b.cost([0]) and b.land_paid[2]==b.cost([2]),"private ledger")
	for side in 2:
		b.groups[side].replenish=false
	b.time=3
	var ally:=b.groups[2]
	var unit:=b.spawn(ally,2,Vector2(50,50))
	b.report_contact(unit)
	check(b.readiness(0,true).level==4 and b.readiness(0).level==5 and b.readiness(1,true).level==5,"private contact")
	b.readiness(0,true).level=3
	check(b.ally_support.request(b,0,"stand") and not b.support.request(b,0,"stand"),"private ability")
	check(b.holding(ally) and not b.holding(b.groups[0]),"private effect")
	b.time=500
	b.readiness(0).level=3
	check(b.support.request(b,0,"stand") and not b.holding(ally),"independent cooldown")
	b.Deathmatch.begin(b)
	check(b.money[0]==1800. and b.money[2]==1800.,"independent refunds")
	s=Session.new(Arenas.arena(42,0))
	b=s._battle
	b.pilot=[false,false]
	b.versus=true
	b.configure_versus(true)
	var first:=[-1,-1]
	var movement:=[0,0]
	for i in 310:
		b.step()
		if i%20==0: frame=s._snapshot(true)
		# Orders and motion must occur together on the field. This tiny
		# contact map can wipe an entire wave before the final snapshot.
		var active:=[false,false]
		for g in b.groups:
			if not g.allied_ai or g.order_id==0 or g.mode==b.HOLD or g.retreat: continue
			for u in g.units:
				if not u.moving or u.role>=4 or u.staging or u.hp<=0.: continue
				active[g.team]=true
				if first[g.team]<0: first[g.team]=b.time
				break
		for side in 2: movement[side]+=int(active[side])
	for side in 2:
		check(b.land_paid[side]==0 and b.land_paid[side+2]>0 and b.money[side]>b.starting_cash,"AI buys independently")
		check(b.groups[side].size==0 and b.groups[side].mode==0,"player group untouched")
		check(first[side]>0 and first[side]<=100,"AI deployed and commanded in the opening")
		check(movement[side]>=20,"ally actually advanced fighting units")
	print("LAN ALLIES checks ",checks," failures ",failures)
	quit(int(failures>0))
