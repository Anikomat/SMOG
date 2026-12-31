extends SceneTree
## Deterministic quiet sector. Compare the same paid roster before and
## after introducing reserves. This deliberately changes the live roster.
const Battle=preload("res://sim/battle.gd")

func _init():
	var grid:=PackedByteArray()
	grid.resize(128*128)
	var h:=PackedInt32Array()
	h.resize(grid.size())
	var b:=Battle.new(1930,{"extent":1024,"grid":grid,"elevation":h,
		"entries":[[[0,128],[0,512],[0,896]],[[1024,128],[1024,512],[1024,896]]],"points":[[512,510,-1]]})
	b.pilot=[false,false]
	b.air.auto_enabled=false
	b.income=0
	var clients:=[]
	for team in 2:
		for sector in 8:
			var g:=b.create(team,"convoy",1)
			g.replenish=false
			for i in 12:
				var sku:=5 if i<4 else 2
				var x:=4. if sku==5 else 161.+12.*(i%3)
				g.roster.append(sku)
				g.size+=1
				var t:=b.spawn(g,sku,Vector2(x if team==0 else 1024.-x,sector*120+18+i*8))
				t.cooldown.fill(999999.)
				if sku==2: clients.append(t)
	var reserve:bool="parked" in b.groups[0]
	var samples:=[]
	var total:=0.
	for i in 165:
		var at:=Time.get_ticks_usec()
		b.step()
		var ms:=(Time.get_ticks_usec()-at)*.001
		if i>=15:
			total+=ms
			samples.append(ms)
	samples.sort()
	print("QUIET reserve ",reserve," field ",b.living.size()," ticks 150 mean %.3f p50 %.3f p95 %.3f"%[
		total/samples.size(),samples[75],samples[142]])
	if not reserve:
		quit()
		return
	var failed:=int(b.living.size()!=128)
	for u in clients: u.ammo=0.
	var waves:=[]
	for i in 80:
		b.step()
		if b.time%5==0: waves.append(b.living.size()-128)
	for i in waves.size():
		if waves[i]!=mini(64,(i/5+1)*16): failed+=1
	print("RECALL trucks by second ",waves," failures ",failed)
	quit(int(failed>0))
