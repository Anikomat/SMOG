extends RefCounted
const Battle=preload("res://sim/battle.gd")
const CENTER:=Vector2(111,388)

# Opt-in starting state only. The battle then uses normal funding, orders,
# damage, queue capacity and service. No scripted repairs or invulnerability.
static func setup(b:Battle):
	b.pilot=[false,false]
	var g:=b.groups[0]
	g.label="轮换演练"
	g.entry=Vector2(0,390)
	g.roster=[0,0,2,5,0,6,7,1,0]
	g.size=g.roster.size()
	var offsets:=[Vector2(-1,10),Vector2(-2,-6),Vector2(7,18),Vector2(-48,3),Vector2(19,-25),Vector2(23,-6),Vector2(26,12),Vector2(18,29),Vector2(-4,-26)]
	for j in g.size:
		var u:=b.spawn(g,g.roster[j],CENTER+offsets[j])
		if j<2:
			var hit:Dictionary=u.model.weapons[0].duplicate()
			hit.damage=100
			for k in (2 if j==0 else 1):
				b.weapons.damage(b,u,hit,null,u.people.pos[3+k])
			u.ammo=60 if j==0 else 35
		if j==2:
			u.hp-=38
			u.people.health[2]=0
			u.people.alive-=1
			g.casualties+=1
			g.record(0,1.0-u.people.effective(u),0.0)
	g.center=CENTER
	var red:=b.groups[1]
	red.roster=[0,0,6,1,2,3]
	red.size=red.roster.size()
	for j in red.size:
		b.spawn(red,red.roster[j],CENTER+Vector2(520+12*(j%2),j*18-45))
	b.issue(red,Battle.ADVANCE,PackedVector2Array([CENTER+Vector2(17,-40),CENTER+Vector2(17,40)]))
