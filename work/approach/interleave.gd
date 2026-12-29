extends SceneTree
# Three simulations in one process. Rotate their order every step so machine
# scheduling and clock changes do not privilege the first or last executable.
const Old=preload("res://old/sim/session.gd")
const First=preload("res://first/sim/session.gd")
const Live=preload("res://sim/session.gd")
const Labels:=["archive","initial","active"]
var errors:=0

func populated(session,count:int):
	var b=session._battle
	b.pilot[1]=false
	for j in count/20:
		var s:=j%2
		var g=b.create(s,"stress",1)
		g.size=20
		var y:=90+1400.*(j/2)/(count/40)
		for i in 20:
			b.spawn(g,int(b.data.formations[(j/2)%9].kinds[i]),Vector2(800+(1-2*s)*(20+(i%5)*29),y+(i/5)*13))
		b.issue(g,b.ADVANCE,PackedVector2Array([Vector2(800,y-55),Vector2(800,y+55)]))

func compare(count:int) -> Dictionary:
	var sessions:=[Old.new(),First.new(),Live.new()]
	var samples:=[[],[],[]]
	var payload:=[{}, {}, {}]
	var last:=[{}, {}, {}]
	for session in sessions: populated(session,count)
	for step in 40:
		for index in 3:
			var k:=(step+index)%3
			var session=sessions[k]
			var b=session._battle
			var t:=Time.get_ticks_usec()
			b.step()
			if step<5: continue
			var simulation:=Time.get_ticks_usec()-t
			var frame=session._snapshot(true)
			var wall:=Time.get_ticks_usec()-t
			samples[k].append([simulation*.001,wall*.001])
			last[k]=frame
			payload[k]={"remaining":b.living.size(),"volleys":b.weapons.fired,"drawn":frame.pos.size()}
		if step<5: continue
		for key in ["pos","prev","members","hp","states","squads","scores","turns","screening","shots","actions","motion"]:
			if last[1][key]!=last[2][key]:
				errors+=1
				if errors<4: printerr("FAIL replay ",count," ",step," ",key)
	var result:={}
	for k in 3:
		var values:Array=samples[k].map(func(v):return v[1])
		values.sort()
		result[Labels[k]]={"median":values[17],"p95":values[33],"payload":payload[k],"steps":samples[k]}
		print(count," ",Labels[k]," median ",values[17]," p95 ",values[33]," ",payload[k])
	return result

func _init():
	var out:={}
	for count in [200,1000,2000]: out[str(count)]=compare(count)
	var file:=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
	file.store_string(JSON.stringify({"errors":errors,"tests":out}))
	file.close()
	print("CHECKS ",errors)
	quit(int(errors!=0))
