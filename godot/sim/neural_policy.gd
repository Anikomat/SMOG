extends RefCounted
# Layout shared with work/neural/train.py. Row major [output, input].
# Only called on the 1 Hz logistics pass, never from the renderer.
const PATH:="res://assets/rotation_net.json"
const WIDTHS:=[20,24,16,7]
var layers:=[]
var biases:=[]
var a:=PackedFloat32Array()
var c:=PackedFloat32Array()
var collecting:=false
var rng:=RandomNumberGenerator.new()
var samples:=[]
var calls:=0

func load_model(path:String=PATH) -> bool:
	layers.clear()
	biases.clear()
	if not FileAccess.file_exists(path): return false
	var data=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or data.get("schema",0)!=2: return false
	if data.get("heads",[])!=["infantry","mechanized","armor","recon","artillery","logistics","group"]: return false
	var stack=data.get("layers",[])
	if not stack is Array or stack.size()!=3: return false
	for i in 3:
		if not stack[i] is Dictionary: return false
		for key in ["w","b"]:
			var values=stack[i].get(key,[])
			if not values is Array or values.size()!=WIDTHS[i+1]*(WIDTHS[i] if key=="w" else 1): return false
			for x in values:
				if not (x is float or x is int) or not is_finite(x) or absf(x)>100: return false
		layers.append(PackedFloat32Array(stack[i].w))
		biases.append(PackedFloat32Array(stack[i].b))
	a.resize(WIDTHS[1])
	c.resize(WIDTHS[2])
	return true

func hidden(x:PackedFloat32Array,y:PackedFloat32Array,i:int):
	var w:PackedFloat32Array=layers[i]
	var bias:PackedFloat32Array=biases[i]
	var offset:=0
	for j in y.size():
		var s:=bias[j]
		for k in x.size():
			s+=x[k]*w[offset+k]
		y[j]=tanh(s)
		offset+=x.size()

func probability(x:PackedFloat32Array,head:int) -> float:
	hidden(x,a,0)
	hidden(a,c,1)
	var s:float=biases[2][head]
	var w:PackedFloat32Array=layers[2]
	for k in c.size():
		s+=c[k]*w[head*c.size()+k]
	return 1.0/(1.0+exp(-clampf(s,-12,12)))

func act(obs:PackedFloat32Array,head:int,tick:int,id:int) -> bool:
	calls+=1
	var p:=probability(obs,head)
	var choice:=rng.randf()<p if collecting else p>=.5
	if collecting: samples.append([tick/5,id,head,Array(obs),int(choice),p])
	return choice

func decide(b,g,candidates:Array,n:int,away:int,deficit:float,limit:int):
	var urgent:=0
	for item in candidates:
		var unit=item[1]
		if unit.hp<.45*unit.model.hp or unit.ammo_level()<10 or (unit.model.k==5 and unit.cargo<.1*unit.model.cargo):
			urgent+=1
	var common:=PackedFloat32Array([g.joined_ratio(),minf(1,b.money[g.account]/160.0),deficit,float(away)/n,
		minf(1,float(candidates.size())/n),b.heat,float(urgent)/candidates.size(),float(g.mode==b.HOLD),
		0,0,0,0,0,0,0,0,0,0,0,0])
	var capacity:=limit
	if limit>1 and (away>0 or candidates.size()>1):
		if not act(common,6,b.time,-1): capacity=1
	var slots:=capacity-away
	if slots<=0: return
	for item in candidates:
		var u=item[1]
		var id:int=item[2]
		var dest:Vector2=g.entry if id<0 else b.rotation.trucks[id].pos
		var obs:=common.duplicate()
		obs[8]=u.hp/u.model.hp
		obs[9]=float(u.people.alive)/u.model.seats
		obs[10]=u.ammo_level()*.01
		obs[11]=u.people.effective(u)
		obs[12]=minf(1,dest.distance_to(u.pos)/300.0)
		obs[13]=float(id>=0)
		obs[14]=u.cargo/u.model.cargo if u.model.k==5 else 0
		obs[15]=float(u.engaged_until>=b.time)
		obs[16]=float(u.response>=b.time)
		obs[17]=minf(1,b.rotation.quote(b,u)/40.0)
		obs[18]=minf(1,u.pos.distance_to(g.center)/200.0)
		obs[19]=float(g.replenish)
		var empty:bool=u.cargo<1 if u.model.k==5 else u.out_of_ammo()
		if empty or u.hp<=.20*u.model.hp or act(obs,u.model.k,b.time,u.id):
			b.rotation.request(b,g,u,id)
			slots-=1
			if slots<=0: break
