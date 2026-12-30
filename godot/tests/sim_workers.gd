extends SceneTree
## Matched trials. Both sessions use the same math backend. Alternate which
## one runs first, keep all comparison and I/O outside the measured interval.
## -- four_lakes 7500 [results.csv] or -- plains 500 --script-only
const Profile=preload("res://tests/sim_profile.gd")
const Compute=preload("res://sim/compute.gd")
const Session=Profile.Session

func game(key:String,workers:bool) -> Session:
	var cfg:=Profile.Maps.load_map(Profile.Maps.folder(key),true,false)
	if cfg.get("map_id","")!=key: return null
	var prev:=Compute.parallel
	Compute.parallel=workers
	var session:=Session.new(cfg)
	Compute.parallel=prev
	session._battle.pilot=[true,true]
	return session

func stats(series:PackedInt64Array) -> String:
	var t:=series.duplicate()
	t.sort()
	var sum:=0
	for v in t: sum+=v
	return "%.2f/%.2f/%.2f"%[sum*.001/t.size(),t[t.size()/2]*.001,t[floori(.95*t.size())]*.001]

func _init():
	var args:=OS.get_cmdline_user_args()
	for flag in ["--script-only","--sim-serial"]:
		if flag in args: args.remove_at(args.find(flag))
	var key:=args[0] if args.size()>0 else "plains"
	var ticks:=int(args[1]) if args.size()>1 else 500
	var sessions:=[game(key,false),game(key,true)]
	if ticks<1 or not sessions[0] or not sessions[1]:
		printerr("Invalid map or duration")
		quit(1)
		return
	var out:FileAccess
	if args.size()>2:
		out=FileAccess.open(args[2],FileAccess.WRITE)
		if not out:
			printerr("Cannot write ",args[2])
			quit(1)
			return
		out.store_csv_line(PackedStringArray(["tick","live","shots","state","serial","workers","serial_step","workers_step"]))
	var time:=[PackedInt64Array(),PackedInt64Array()]
	var computation:=[0,0]
	var frames:=[{},{}]
	var a:Profile.Battle=sessions[0]._battle
	var b:Profile.Battle=sessions[1]._battle
	print("PAIRED ",key," native ",b.map.native," workers ",a.parallel," ",b.parallel)
	for i in ticks:
		for j in 2:
			var mode:=(j+i)%2
			var session:Session=sessions[mode]
			var begin:=Time.get_ticks_usec()
			session._battle.step()
			var stepped:=Time.get_ticks_usec()
			frames[mode]=session._snapshot(true)
			time[mode].append(Time.get_ticks_usec()-begin)
			computation[mode]=stepped-begin
		var digest:=Profile.digest(a)
		if a.weapons.tested!=b.weapons.tested or digest!=Profile.digest(b) or a.front.linked!=b.front.linked or frames[0]!=frames[1] or sessions[0]._fading!=sessions[1]._fading:
			printerr("FAIL serial and worker sessions differ at tick ",a.time)
			for k in frames[0]:
				if frames[0][k]!=frames[1][k]: printerr("FAIL field ",k)
			quit(1)
			return
		if out: out.store_csv_line(PackedStringArray([a.time,a.living.size(),a.weapons.fired,digest,time[0][-1],time[1][-1],computation[0],computation[1]]))
		if a.time%250==0:
			if out: out.flush()
			print("AT ",a.time," live ",a.living.size()," shots ",a.weapons.fired," last 250 mean/median/p95 serial ",stats(time[0].slice(-250))," workers ",stats(time[1].slice(-250)))
		if a.winner>=0: break
	if out: out.close()
	print("WORKERS steps ",a.time," mean/median/p95 serial ",stats(time[0])," workers ",stats(time[1])," score ",a.scores," state ",Profile.digest(a)," failures 0")
	quit()
