extends SceneTree
## Run without arguments for checks. Append -- --export <directory> to
## produce the tables from the same models and profiles used in a battle.
const Battle=preload("res://sim/battle.gd")
const C=Battle.Catalog
const P=Battle.Pace
const Era=Battle.Eras
const Air=Battle.Airspace
const Fire=Air.Combat
const Climate=Battle.EnvironmentSim.Climate
const Skills=preload("res://sim/tactical_support.gd")
const Support=preload("res://sim/support_ranges.gd")
const Gate=preload("res://sim/escalation.gd")
const DT=Battle.DT
const ART=Skills.Artillery
const SNOW=Skills.Blizzard
const NUKE=Skills.Nuclear
var failed:=0
var checked:=0
var hulls:=[["年代","机型","任务","燃料基准s","巡航m/s","巡航km/h","最高km/h","巡航每步m","基准高度m","对空水平探测m","晴天对地视距m","基础整备s","判断"]]
var arms:=[["年代","载具或班组","武器","计距","最小m","最大m","探测m","射高或最高投放m","弹速m/s","基准间隔s","每机或每班备弹","命中容差半径m","群伤半径m","散布或偏差m","判断"]]
var areas:=[["地图边长km","指令","DEFCON","预警s","持续s","冷却s","目标限制","内圈或起始半径m","最大作用半径m","散布与范围判断"]]
var weather:=[["气候","天气","基准风速m/s","基准每步漂移m","雾量","雨量","雪量","气温℃","视距倍率","武直视距m","攻击机对地视距m","基准烟羽长度上限m","判断"]]

func check(passed:bool,why:String):
	checked+=1
	if passed: return
	failed+=1
	printerr("FAIL ",why)

func write_table(root_dir:String,title:String,table:Array):
	var stream:=FileAccess.open(root_dir.path_join(title+".csv"),FileAccess.WRITE)
	check(stream!=null,title)
	if not stream: return
	for row:Array in table:
		check(row.size()==table[0].size(),title+" 列数 "+str(row))
		var cells:=PackedStringArray()
		for v in row: cells.append(String.num(v,3) if v is float else str(v))
		stream.store_csv_line(cells)
	stream.close()

func fixed_wing(b:Battle,era:int,nato:bool):
	var year:String=Era.LABELS[era]
	for kind in C.JETS.size():
		var p:=Air.Jet.new(kind,0,kind,0,era,nato)
		var m:=p.model
		var sensor:=P.metres(m.sensor)
		var reach:=P.metres(m.reach)
		p.launch(Vector2(10.,10.),Vector2(800.,10.),0,1000.,DT)
		p.steer(Vector2(800.,10.),m.speed,m.alt,DT)
		var step:=P.metres(p.pos.distance_to(p.prev))
		check(absf(step-m.speed*DT)<.001,m.name+" 平飞位移")
		check(m.sensor>=m.reach and m.speed<=m.dash and m.alt>0.,m.name+" 空中尺度")
		var ground:=P.metres(b.air.ground_sight(b,p))
		check(absf(ground-P.metres(m.ground_sight))<=P.METRES*.5,m.name+" 晴天对地视野")
		var task:=PackedStringArray()
		for id in m.tasks: task.append(C.TASKS[id])
		var judgment:="最大斜距不超过水平搜索半径，离图返航"
		if kind==C.STRIKER: judgment="晴天对地视距覆盖水平投放距离，目标需已见"
		if kind==C.BOMBER: judgment="按指令投放，侦察视距不限制选区"
		hulls.append([year,m.name,"/".join(task),m.fuel,m.speed,m.speed*3.6,m.dash*3.6,step,m.alt,sensor,ground,m.service,judgment])
		if kind<=C.INTERCEPTOR:
			arms.append([year,m.name,"空空导弹","斜距",P.metres(Fire.AIR_MIN),reach,sensor,"",Fire.AIR_MPS[kind],
				3.8*P.RELOAD/C.FLIGHT_RATE,m.missiles,P.metres(Fire.HIT_RADIUS),0.,"无落点散布","近距碰撞再判命中，尾追最远距离可缩至65%"])
		elif kind==C.STRIKER:
			check(ground>reach and C.STRIKE_RUN<=C.RELEASE_LIMIT and C.RELEASE_LIMIT<m.alt,m.name+" 投放窗口")
			for bomb in [false,true]:
				var shot:=Fire.BOMB if bomb else Fire.STRIKE
				var error:=P.metres(Fire.dispersion(bomb,m.reach,m.scatter,1.,false))
				var offset:="，双投前后各偏%d"%P.metres(Fire.PAIR_OFFSET) if bomb else ""
				arms.append([year,m.name,"近援炸弹" if bomb else "对地导弹","水平",P.metres(Fire.RELEASE_MIN),reach,
					ground,C.RELEASE_LIMIT,Fire.BOMB_MPS if bomb else Fire.STRIKE_MPS,Fire.PAIR_GAP*DT,
					m.bombs if bomb else m.missiles,"",P.metres(shot.blast),"最远处半径%.2f"%error+offset,
					"每对分两次复核友军。林地散布×1.25，核尘扩大散布"])
		else:
			var jitter:=P.metres(Fire.CARPET_JITTER*m.scatter)
			var gap:=P.metres(C.PATTERN.x/C.RACK)
			check(jitter<gap*.5 and P.metres(C.PATTERN.y/C.FORMATION)==gap,m.name+" 落点分区")
			arms.append([year,m.name,"地毯轰炸","全图选区","","",ground,"","","",m.bombs,"",P.metres(Fire.BOMB.blast),
				"各格中心半径%.2f"%jitter,"%d×%d米落点框，溅射最远越框%.2f米，飞行%.1f秒"%
				[P.metres(C.PATTERN.x),P.metres(C.PATTERN.y),P.metres(Fire.BOMB.blast)+jitter-gap*.5,Fire.CARPET_SECONDS]])

func combined(b:Battle,era:int,nato:bool):
	var year:String=Era.LABELS[era]
	var h:Dictionary=b.data.units[Era.sku(C.HIND,era,nato)]
	var speed:=P.kmh(h.speed)
	check(is_equal_approx(speed,C.HIND_KMH[era]),h.name+" 速度")
	var g:=b.groups[0]
	var u:=b.spawn(g,h.sku,Vector2(100.,100.))
	u.goals=PackedVector2Array([Vector2(800.,100.)])
	u.heading=0.
	u.velocity=Vector2.RIGHT*h.speed
	b.time=100
	b.air.helicopter(b,g,u)
	var step:=P.metres(u.pos.x-100.)
	check(absf(step-speed*DT/3.6)<.001,h.name+" 实际巡航")
	hulls.append([year,h.name,"武直伴随","",speed/3.6,speed,speed,step,"94–146",P.metres(h.sight),
		P.metres(h.sight),"","沿用战斗群补给。交战160米，规避隐蔽22米，降落返补"])
	for w in h.weapons:
		var deviation:=P.metres(Battle.Ballistics.deviation_limit(w,w.range,1.))
		arms.append([year,h.name,w.name,"水平",P.metres(w.min),P.metres(w.range),P.metres(h.sight),"","",w.cycle,
			h.at_capacity if w.anti_tank else floori(100./w.cost),"",0.,"最远静止椭圆%.2f×%.2f半轴"%[deviation*1.35,deviation],
			"需共享接触才能充分利用射程" if w.range>h.sight else "晴天目视覆盖射程"])
	for m in b.data.units:
		if m.nato!=nato or m.era!=era or (m.id not in [C.GUN,C.SAM] and m.k!=0): continue
		var man:bool=m.k==0
		var burst:bool=m.id==C.GUN
		var spec:Dictionary=m.manpads if man else m.aa
		var reach:=P.metres(spec.range)
		var tip:="实际射手发射，需见敌且在射高内" if man else "水平雷达与斜距分计，平地射高同时受最大仰角和斜距限制"
		check(spec.sensor>spec.range and spec.range>spec.min and spec.ceiling<=reach,m.name+" 可达域")
		if not man:
			check(spec.ceiling<=reach*spec.slope/sqrt(1.+spec.slope*spec.slope),m.name+" 射高")
			check(m.weapons[0].range==spec.range and m.weapons[0].min==spec.min and m.weapons[0].cycle==spec.cycle,m.name+" 卡面与结算")
		var count:int=spec.rounds if man else (floori(100./m.weapons[0].cost) if burst else m.at_capacity)
		arms.append([year,m.name,spec.name if man else m.weapons[0].name,"斜距",P.metres(spec.min),reach,P.metres(spec.sensor),
			spec.ceiling,spec.mps,spec.reload_ticks*DT if man else spec.cycle,count,P.metres(Fire.BURST_RADIUS if burst else Fire.HIT_RADIUS),
			0.,"曳光仅表现，每轮一次命中判定" if burst else "无落点散布",tip])

func support():
	for km in [2,4,6,8,10]:
		var r:=Support.new(km*P.WORLD_PER_KM)
		check(r.point<=r.core and r.core<r.edge and r.snow<r.limit and ART.HE.blast<r.artillery,"支援边界 "+str(km))
		areas.append([km,"远程炮击",Gate.GATES.artillery,ART.WARNING*DT,ART.DURATION*DT,ART.COOLDOWN*DT,
			"全图，开局准备%d秒"%(ART.INITIAL*DT),"",P.metres(r.artillery),"%d发，首发偏差≤%d米，其余≤%d米，单发群伤半径%d米在圈内"%
			[ART.ROUNDS,P.metres(ART.FIRST_RADIUS),P.metres(r.artillery-ART.HE.blast),P.metres(ART.HE.blast)]])
		areas.append([km,"增援加急",Gate.GATES.stand,0.,Skills.STAND_TIME*DT,Skills.STAND_COOLDOWN*DT,
			"本方指挥权限内的战斗群","","","免集结，无空间半径，不提高移动速度"])
		areas.append([km,"局部暴雪",Gate.GATES.blizzard,SNOW.WARNING*DT,SNOW.DURATION*DT,SNOW.COOLDOWN*DT,
			"全图",P.metres(r.snow),P.metres(r.limit),"每%d秒结算，风与地形使前沿不规则，硬上限不变"%(SNOW.PERIOD*DT)])
		areas.append([km,"战术核打击",Gate.GATES.nuclear,NUKE.WARNING*DT,0.,NUKE.COOLDOWN*DT,
			"有效据点%d米内"%P.metres(r.point),P.metres(r.core),P.metres(r.edge),
			"无随机偏差，内圈可废点，清场半径%d米，外圈渐弱，核尘全图叠加"%P.metres(minf(r.core*Battle.EnvironmentSim.Crater.CLEAR,r.edge))])

func sky(b:Battle):
	var sight:float=b.data.units[C.HIND].sight
	var scan:float=C.jet(C.STRIKER,1).ground_sight
	for season in ["temperate","continental"]:
		for mode in Climate.MODES:
			var sky_state:=Climate.new(91,season,{"weather":mode})
			var wind:=sky_state.wind.length()
			var view:=sky_state.vision
			weather.append(["温带" if not sky_state.cold else "大陆性",Climate.NAMES[sky_state.current],wind,wind*DT,
				sky_state.mist,sky_state.rain,sky_state.snow,sky_state.temperature,view,P.metres(sight*view),
				P.metres(roundf(scan*view)),wind*Battle.EnvironmentSim.SMOKE_SECONDS,"目视乘天气倍率，雷达不乘；核尘另计，实战风速随阵风变化"])
			sky_state.step(1)
			check(sky_state.drift.is_equal_approx(sky_state.wind*DT/P.METRES),season+" "+mode+" 风速")
			check(view>=.51 and view<=1.,mode+" 能见度")

func bounds(b:Battle):
	# A straight burst can be in flight longer than the short guidance
	# predictor. The display and simulated first shell share this solution.
	var origin:=Vector3.ZERO
	var at:=Vector3(610.,0.,620.)
	var velocity:=Vector3(0.,76.,0.)
	var speed:float=b.data.units[C.GUN].aa.mps*P.MAP_PER_MPS
	var point:=Fire.gun_lead(b.air,origin,at,velocity,speed,true)
	var time:=point.length()/speed
	check(time>1.4 and (at+velocity*time).distance_to(point)<.001,"远距离高炮时间")
	var env:=b.environment
	var p:=Vector2.ONE*b.map.pitch*20.8
	b.map.tiles[b.map.index(p)]=0
	env.climate.wind=Vector2(10.,0.)
	env.start_fire(-912,p,1.,100)
	env.time=5
	env.update_smoke()
	check(env.smoke_cells.has(b.map.index(p+Vector2.RIGHT*P.units(10.))) and not env.smoke_cells.has(b.map.index(p+Vector2.RIGHT*P.units(25.))),"烟羽一秒")
	var id:=b.air.buy(b,0,C.FIGHTER)
	var f:=b.air.flights[id]
	f.task=C.CAP
	var jet:Air.Jet=f.aircraft[0]
	jet.launch(p,p+Vector2.RIGHT,0,b.map.extent,DT)
	b.map.atomic_visibility=.6
	b.air.collect(b)
	check(b.air.covered(0,p+Vector2.RIGHT*jet.model.sensor*.59) and not b.air.covered(0,p+Vector2.RIGHT*jet.model.sensor*.61),"核尘影响制空覆盖")

func _init():
	var b:=Battle.new()
	b.map.visibility=1.
	for nato in [false,true]:
		for era in Era.LABELS.size():
			fixed_wing(b,era,nato)
			combined(b,era,nato)
	support()
	sky(b)
	bounds(b)
	check(hulls.size()==31 and arms.size()==73 and areas.size()==21 and weather.size()==13,"全量清单")
	var args:=OS.get_cmdline_user_args()
	var export_at:=args.find("--export")
	if export_at>=0 and not failed:
		var folder:=args[export_at+1]
		write_table(folder,"空中装备尺度",hulls)
		write_table(folder,"空战武器尺度",arms)
		write_table(folder,"战术支援尺度",areas)
		write_table(folder,"天气尺度",weather)
	print("AIR SCALE ",checked," checks, ",failed," failures. Rows ",[hulls.size()-1,arms.size()-1,areas.size()-1,weather.size()-1])
	quit(int(failed>0))
