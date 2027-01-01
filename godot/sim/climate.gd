extends RefCounted
const Pace=preload("res://sim/pace.gd")
const DT=preload("res://sim/squad.gd").DT

# There is no dependence on camera time, render rate or the combat RNG.
# One tick is 200 ms. Accumulation and drainage continue between fronts.
const MODES:=["clear","overcast","mist","rain","squall","snow"]
const NAMES:=["晴","多云","雾","降雨","风暴","降雪"]
# clouds, mist, rain, snowfall, wind (m/s), temperature in a temperate theatre
const PROFILES:=[
	[.09, .01, 0., 0., 2.4, 19.],
	[.66, .11, 0., 0., 4., 16.],
	[.57, .91, 0., 0., 1.1, 11.],
	[.81, .32, .64, 0., 5.6, 13.],
	[1., .48, 1., 0., 11.2, 10.],
	[.82, .46, 0., .83, 5.2, -5.]
]
const CLEAR:=0
const OVERCAST:=1
const MIST:=2
const RAIN:=3
const SQUALL:=4
const SNOW:=5
var rng:=RandomNumberGenerator.new()
var cold:=false
var automatic:=true
var current:=CLEAR
var target:=CLEAR
var start:=0
var end:=0
var next:=0
var angle:=0.
var initial_angle:=0.
var target_angle:=0.
var clouds:=.09
var mist:=.01
var rain:=0.
var snow:=0.
var wind:=Vector2.RIGHT
var temperature:=19.
var wet:=0.
var pack:=0.
var vision:=1.
var start_values:=PackedFloat32Array()
var target_values:=PackedFloat32Array()
var elapsed:=0
var flash_at:=-100
var strike_at:=0
var drift:=Vector2.ZERO
var initial_wet:=0.
var initial_pack:=0.
var origin_seed:=0

func _init(seed_value:int,season:String,cfg:Dictionary):
	origin_seed=seed_value^0x69b1262
	cold=season=="continental"
	initial_wet=clampf(float(cfg.get("wetness",0.)),0.,1.)
	initial_pack=clampf(float(cfg.get("snowpack",.53 if cold else 0.)),0.,1.)
	reset(str(cfg.get("weather","auto")))

func reset(mode:String):
	rng.seed=origin_seed
	automatic=not mode in MODES
	elapsed=0
	drift=Vector2.ZERO
	angle=rng.randf_range(-PI,PI)
	wet=initial_wet
	pack=initial_pack
	next=rng.randi_range(325,490)
	flash_at=-100
	strike_at=30
	set_front(mode if not automatic else "clear",0.)
	sample(0.)

func profile(i:int) -> PackedFloat32Array:
	var v:=PackedFloat32Array(PROFILES[i])
	if cold and i!=SNOW: v[5]-=21.
	if cold and i in [RAIN,SQUALL]:
		# The same storm track produces sleet or blowing snow in the cold theatre.
		v[3]=v[2]
		v[2]=0.
		v[1]+=.11
	return v

func set_front(mode:String,seconds:=0.):
	var i:=MODES.find(mode)
	if i<0: return
	target=i
	start=elapsed
	end=start+roundi(maxf(0.,seconds)*5.)
	initial_angle=angle
	target_angle=angle+(rng.randf_range(-1.14,1.14) if seconds>0. else 0.)
	start_values=PackedFloat32Array([clouds,mist,rain,snow,wind.length(),temperature])
	target_values=profile(i)
	if end==start: sample(1.)

func sample(t:float):
	var f:=smoothstep(0.,1.,t) if start!=end else 1.
	if f>=.5: current=target
	angle=lerp_angle(initial_angle,target_angle,f)
	clouds=lerpf(start_values[0],target_values[0],f)
	mist=lerpf(start_values[1],target_values[1],f)
	rain=lerpf(start_values[2],target_values[2],f)
	snow=lerpf(start_values[3],target_values[3],f)
	var gust:=1.+.094*sin(elapsed*.117)+.076*sin(elapsed*.044)
	wind=Vector2.RIGHT.rotated(angle+.07*sin(elapsed*.021))*lerpf(start_values[4],target_values[4],f)*gust
	temperature=lerpf(start_values[5],target_values[5],f)
	vision=clampf(1.-maxf(0.,mist-.01)*.45-rain*.115-snow*.17, .51,1.)

func step(now:int):
	elapsed=now
	if automatic and now>=next:
		var options:Array
		match target:
			CLEAR: options=[OVERCAST] # Clouds build before rain or ground fog.
			MIST: options=[OVERCAST,CLEAR]
			OVERCAST: options=[CLEAR,SNOW if cold else RAIN,SQUALL]
			SQUALL: options=[SNOW if cold else RAIN,OVERCAST]
			_: options=[OVERCAST,SQUALL,MIST]
		set_front(MODES[options[rng.randi_range(0,options.size()-1)]],rng.randf_range(16.,31.))
		next=end+rng.randi_range(240,495)
	sample(float(now-start)/maxi(1,end-start))
	# Store horizontal displacement in world units. Wind stays in m/s
	# for the weather display, storm response and particle effects.
	drift+=wind*Pace.units(DT)
	if rain>.83 and now>=strike_at:
		flash_at=now
		strike_at=now+rng.randi_range(38,99)
	var melt:=minf(pack,maxf(temperature,0.)*.000078)
	pack=clampf(pack+snow*.003-melt,0.,1.)
	var evaporation:=maxf(0.,temperature)*.000052*(1.-.70*clouds)
	wet=clampf(wet+rain*.0045+melt*.77-(evaporation+.00022)*(1.-pack),0.,1.)

func speed(tile:int,foot:bool,tracked:bool) -> float:
	if tile==5: return 1.
	if tile==1 or tile==6: return 1.-.04*wet-.08*pack
	var soft:=1. if tile!=3 else .44
	return 1.-soft*wet*(.12 if foot else (.16 if tracked else .29))-.15*pack

func snapshot() -> Dictionary:
	var caption:=current
	if snow>.38: caption=SNOW
	return {"weather":caption,"auto":automatic,"cold":cold,"clouds":clouds,"mist":mist,
		"rain":rain,"snow":snow,"wind":wind,"temp":temperature,"wet":wet,"pack":pack,"vision":vision,
		"drift":drift,"flash":flash_at,"target":target,"eta":maxi(0,end-elapsed)}
