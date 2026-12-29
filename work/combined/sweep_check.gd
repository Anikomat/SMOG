extends SceneTree
# Actual gameplay clocks, targeting, fog, queues, hit tests and wreck handling.
const Session=preload("res://sim/session.gd")
const Field=preload("res://view/field.gd")
const Battle=Session.Battle
const Air=Battle.Airspace
const Jet=Air.Jet
const C=Air.Catalog
const Combat=Air.Combat
var checks:=0
var failures:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		if failures<20: printerr("FAIL ",label)

func arena(size:=1600,seed_value:=235) -> Session:
	var cells:=PackedByteArray()
	cells.resize((size/8)**2)
	var h:=PackedInt32Array()
	h.resize(cells.size())
	var sim:=Session.new({"seed":seed_value,"extent":size,"grid":cells,"elevation":h,"points":[[size/2,size/2,-1]],
		"entries":[[[1,40],[1,size/2],[1,size-40]],[[size-1,40],[size-1,size/2],[size-1,size-40]]]})
	var b:=sim._battle
	b.pilot=[false,false]
	b.air.auto_enabled=false
	for g in b.groups:
		g.replenish=false
		g.feed=false
		g.size=0
	return sim

func spawn(b:Battle,t:int,model:int,pos:Vector2) -> Battle.Squad:
	var g=b.groups[t]
	g.size+=1
	g.roster.append(model)
	return b.spawn(g,model,pos)

func task(b:Battle,t:int,kind:int,mission:int,sector:=-1,era:=1) -> Air.Flight:
	var id:=b.air.buy(b,t,kind,true,era)
	check(id>=0 and b.air.assign(b,t,id,mission,sector),"mission accepted")
	return b.air.flights[id]

func _init():
	var smallest=INF
	var errs:={}
	var worst:={}
	var files={}
	var minDepth:=1.
	var edges:={}
	var steps:=0
	for n in [800,900,1000,1200,1600,2000,4000]:
		var b=arena(n)._battle
		for team in 2:
			for era in 3:
				for stamp in range(0,120):
					b.time=stamp
					b.air=Air.new(n,74219+stamp*319)
					b.money[team]=6000.
					var f=task(b,team,C.FIGHTER,C.CAP,-1,era)
					b.air.launch(b,f)
					var lead=f.aircraft[0]
					var wing=f.aircraft[1]
					var label=str(n," ",team," ",era," ",stamp," ",lead.ingress," ",lead.outward)
					var near=INF
					var escaped=false
					var at=""
					var depth=0.
					for j in 370:
						b.time+=1
						for p in f.aircraft:
							if p.active:
								b.air.fly(b,f,p)
								if p.active and not C.is_inside(p.pos,n):
									if not escaped: at=str(j," ",p.pos," ",p.state)
									escaped=true
						if not lead.active and not wing.active:break
						depth=maxf(depth,(lead.pos.x if not team else n-lead.pos.x)/n)
						if lead.active and wing.active:
							var d=lead.pos.distance_to(wing.pos)
							if d<near:
								if not escaped: at=str(j," ",lead.pos," ",wing.pos," ",lead.state," ",wing.state)
								near=d
					minDepth=minf(minDepth,depth)
					smallest=minf(smallest,near)
					steps+=1
					for issue in ["gap" if near<10. else "","edge" if escaped else "","short" if depth<.46 else "","stall" if b.air.stats[team].returned!=2 else ""]:
						if issue=="":continue
						errs[issue]=errs.get(issue,0)+1
						if not files.has(issue): files[issue]=label+" "+at
						var leg=str(lead.ingress," ",lead.outward)
						edges[leg]=edges.get(leg,0)+1
						if stamp==0 and n!=1600:print(issue," ",label," ",at)
	print("SUMMARY ",steps," ",smallest," ",minDepth," ",errs," ",files," ",edges)
	quit()
