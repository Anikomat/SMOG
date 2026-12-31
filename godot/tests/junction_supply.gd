extends "res://tests/field_supply.gd"
func _init():
	var b:=field()
	var g:=b.groups[0]
	var armor:=b.create(0,"column",1)
	var clients:=[]
	for i in 6:
		clients.append(add(b,g,2,Vector2(270,190+i*7)))
		var t=add(b,g,5,Vector2(186+i*7,200))
		t.cargo=0.
		t.heading=PI
		var a=add(b,armor,2,Vector2(150,165-i*7))
		a.heading=PI*.5
		a.goals=PackedVector2Array([Vector2(150,310-i*7)])
		a.route=a.goals.duplicate()
	for i in 400:
		b.step()
		if g.parked.size()==6: break
	var arrived:=0
	for u in armor.units:
		if u.pos.y>225: arrived+=1
	print("MARSHAL tick ",b.time," parked ",g.parked.size()," crossed ",arrived," crashes ",b.discipline.crashes[0])
	check(g.parked.size()==6 and arrived==6,"all trucks and armour clear the crossing")
	for u in clients: u.ammo=0.
	var supplied:=0
	for i in 600:
		b.step()
		supplied=0
		for u in clients:
			if u.ammo>99.9: supplied+=1
		if supplied==6: break
	print("RESUPPLY tick ",b.time," supplied ",supplied," crashes ",b.discipline.crashes[0])
	check(supplied==6 and b.discipline.crashes[0]==0,"all tanks resupplied without a crash")
	quit(int(failed>0))
