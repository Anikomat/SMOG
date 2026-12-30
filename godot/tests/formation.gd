extends SceneTree
const B=preload("res://sim/battle.gd")
const F=B.Deployment.Formation
const Era=B.Eras
const Arena=preload("res://tests/arenas.gd")
var checks:=0
var failures:=0

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",what)

func lift_ok(b,ids:Array) -> bool:
	var lift:=F.capacity(b.data,ids)
	return ids.size()==F.SIZE and lift.x>=1 and lift.y>=lift.x and ids.any(func(id): return b.data.units[id].k==5)

func test_packs():
	var b:=B.new(412,B.Maps.load_map(B.Maps.folder("freight"),true,false))
	var f=F.new()
	f.prepare(b)
	b.pilot=[true,true]
	b.economy.decide(b,0)
	check(b.data.formations.size()*2==F.COUNT,"manual and AI share the package catalogue")
	var distinct:={}
	for choice in F.COUNT:
		var base:Array=f.base[choice]
		distinct[str(base)]=true
		check(b.cost(base)==f.prices[choice],"actual minimum price per package")
		for era in [Era.EARLY,Era.MID,Era.LATE]:
			var ids:=F.pack(b.data,choice,era)
			check(lift_ok(b,ids) and ids.all(func(id):return b.data.units[id].era==era),"lift / supply / era %d %d"%[choice,era])
			for phase in 4:
				var roster:=ids.duplicate()
				var budget:int=b.cost(roster)+[0,20,80,300][phase]
				b.air.director.packs[0]=phase
				b.air.director.augment(b,0,roster,budget,true)
				check(lift_ok(b,roster) and b.cost(roster)<=budget,"AA augmentation %d %d %d"%[choice,era,phase])
			var cap:int=f.prices[choice]+[0,40,360][era]
			for learned in [false,true]:
				var roster:=base.duplicate()
				if learned: b.economy.equip(b,0,roster,cap,choice)
				else: f.equip(b,0,roster,cap,choice)
				check(lift_ok(b,roster) and b.cost(roster)<=cap,"affordable upgrades")
	check(distinct.size()==F.COUNT,"distinct legal decisions")
	check(f.min_price==Array(f.prices).min(),"no unpurchasable kits below minimum")

func test_model():
	var f:=F.new()
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty(): check(f.load_policy(args[0]),"candidate loads")
	check(f.label!="rules" and f.weights.size()==F.N*F.COUNT,"trained checkpoint %s"%f.label)
	var source:=f.weights.duplicate()
	var path:="user://rejected.json"
	var data:={"schema":F.SCHEMA,"features":F.CONTEXT.duplicate(),"weights":Array(source)}
	for field in ["schema","features","shape","type","bound"]:
		var corrupt:=data.duplicate(true)
		match field:
			"schema": corrupt.schema="formation-0"
			"features": corrupt.features.reverse()
			"shape": corrupt.weights.append(0.)
			"type": corrupt.weights.fill("0")
			"bound": corrupt.weights.fill(100000.)
		var out:=FileAccess.open(path,FileAccess.WRITE)
		out.store_string(JSON.stringify(corrupt))
		out.close()
		check(not f.load_policy(path) and f.weights==source,"atomic rejection of "+field)
	var b:=B.new(79,Arena.arena(79,6))
	f.prepare(b)
	var zero:=[0,0,0,0,0,0]
	check(f.select(b,0,f.min_price-1,zero,zero,0,0.,0)==-1,"no decision below floor")
	check(f.calls==[0,0] and f.samples.is_empty(),"unaffordable decisions are not learned")
	f.record=true
	var first:=f.select(b,0,1200,zero,zero,0,.25,0)
	var x:Array=f.samples[0][2]
	check(f.samples[0][3].size()==F.COUNT and first==f.samples[0][4],"all affordable and only chosen kit recorded")
	check(x.size()==F.N and is_equal_approx(x[-1],x[-2]*.25),"feature order and interaction")
	check(is_equal_approx(x[-2],clampf((x[4]*b.map.extent-420.)/400.,-1.,1.)),"travel uses actual map extent")
	var other:=f.select(b,1,f.min_price,zero,zero,0,.25,0)
	check(other>=0 and f.prices[other]==f.min_price and f.last==[first,other],"shared weights with separate budgets and memories")
	f.weights.clear()
	f.last=[-1,-1]
	var rules:=f.select(b,0,1200,zero,zero,0,.25,0)
	var next:=f.select(b,0,1200,zero,zero,0,.25,0)
	check(rules>=0 and rules/2!=next/2,"rule fallback and repeat penalty")
	print("FORMATION policy ",f.label," actions ",F.COUNT," weights ",source.size()," cheapest ",f.min_price)

func _init():
	test_packs()
	test_model()
	print("FORMATION checks ",checks," failures ",failures)
	quit(int(failures>0))
