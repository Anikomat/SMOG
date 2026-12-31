extends SceneTree
const Session=preload("res://sim/session.gd")
const Battle=Session.Battle
const Era=Battle.Eras
const Armor=Battle.Weapons.Armour
const Catalog=Battle.Catalog
var tests:=0
var failures:=0
func check(ok:bool,desc:String):
	tests+=1
	if not ok:
		failures+=1
		printerr("FAIL ",desc)

func _init():
	var s:=Session.new()
	var b:=s._battle
	b.pilot=[false,false]
	var g:=b.groups[0]
	var instances:=[]
	for era in 3:
		for i in 21:
			var id:=Era.sku(i,era)
			var m:Dictionary=b.data.units[id]
			check(m.id==i and m.sku==id and m.era==era and m.price==m.equipment+m.wage*m.seats and m.equipment>0,"identity and cost "+str(id))
			var u:=b.spawn(g,id,Vector2(395+era*40,120+i*40))
			check(u.hp>0 and u.model.sku==id and u.people.alive==m.seats,"spawn "+str(id))
			for w in m.weapons:
				check(w.pen>0 and w.range>w.min and w.cycle>0 and w.damage>0,"weapon "+str(id))
		for kind in Catalog.JETS.size():
			b.money[0]=2000.
			s._apply(["air_buy",kind,era])
			var f=b.air.flights[-1]
			var jet=f.aircraft[0].model
			check(jet.era==era and f.era==era and f.aircraft[0].rounds==jet.ordnance and b.money[0]==2000.-jet.price,"air economics")
		var v:=b.spawn(b.groups[1],Era.sku(2,era),Vector2(650.,790.))
		instances.append(v)
	var snapshot:=s._snapshot(false)
	check(snapshot.groups[0].deployed.count(1)==63 and snapshot.air.crews.size()==12,"all variants in one formation")
	var shots:=[]
	for era in 3:
		var w:Dictionary=instances[era].model.weapons[0]
		var cells:=[]
		for target in instances:
			var origin:Vector2=target.pos+Vector2.LEFT*100.
			b.rng.seed=1068
			var before:float=target.hp
			b.weapons.damage(b,target,w,instances[era],Vector2.INF,1.,-1,origin)
			cells.append(snappedf(before-target.hp,.01))
			target.hp=before
		print("1000m front ",Era.LABELS[era]," shooter -> 70s / 80s / 90s ",cells)
		shots.append(cells)
	check(shots[2][0]>shots[0][2]*8. and shots[1][1]>shots[0][1]*2.,"frontal generation gap")
	var tank=instances[2]
	var gun:Dictionary=instances[0].model.weapons[0]
	var side:Vector2=tank.pos+Vector2.DOWN*100.
	var front:Vector2=tank.pos+Vector2.LEFT*100.
	var back:Vector2=tank.pos+Vector2.RIGHT*100.
	check(Armor.factor(tank,gun,side,100)>Armor.factor(tank,gun,front,100)*7.,"older gun viable on flank")
	check(Armor.factor(tank,gun,back,100)>Armor.factor(tank,gun,side,100),"rear weakest")
	var ap:Dictionary=instances[1].model.weapons[0]
	check(Armor.penetration(ap,190)<Armor.penetration(ap,20),"kinetic range decay")
	var heat:Dictionary=b.data.units[7].weapons[0]
	var tandem:Dictionary=b.data.units[Era.sku(7,2)].weapons[0]
	check(Armor.penetration(heat,190)==Armor.penetration(heat,20),"chemical penetration independent of range")
	var mitigated:=Armor.factor(tank,heat,front,40.)
	check(tank.panels==3 and Armor.factor(tank,tandem,front,40.)>mitigated,"tandem and read-only scoring")
	for i in 3: Armor.factor(tank,heat,front,40.,true)
	check(tank.panels==0 and Armor.factor(tank,heat,front,40.)>mitigated,"finite panels")
	var unit=b.groups[0].units[21+2]
	var ref:int=unit.model.sku
	unit.hp=0
	g.size=63
	b.recover()
	check(g.losses.has(ref),"loss keeps variant")
	b.money[0]=2000.
	b.time=25
	b.advance()
	check(g.units[-1].model.sku==ref and b.money[0]==2000.-b.Reinforcements.price(b,ref),"paid replacement keeps variant")
	for i in 85: b.step()
	var guns=Catalog.jet(Catalog.FIGHTER,2)
	var old=Catalog.jet(Catalog.FIGHTER,0)
	check(guns.sensor>old.sensor and guns.reach>old.reach and guns.price>old.price and guns.ordnance>old.ordnance,"air upgrade")
	print("ERAS checks ",tests," failures ",failures)
	quit(1 if failures else 0)
