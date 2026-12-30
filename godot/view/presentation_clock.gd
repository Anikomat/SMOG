extends RefCounted
## A new snapshot contains the two most recent motion segments. On receipt
## keep the same point in time, then approach the next pose at the measured
## delivery cadence. Simulation credit and command timing are independent.
const BUFFER:=.32
var period:=1.
var age:=0.
var rate:=1.
var sampled:=false

func advance(alpha:float,ticks:float,received:bool) -> float:
	age+=ticks
	if received:
		# Prefer a slightly late display to extrapolating unconfirmed motion.
		if sampled: period=lerpf(period,clampf(age,.5,6.),.25)
		age=0.
		sampled=true
		alpha=maxf(-1.,alpha-1.)
		rate=(1.-BUFFER-alpha)/maxf(1.,period)
	return minf(1.,alpha+rate*ticks)

# F3 samples completed steps over wall time, including time spent waiting
# for the client to present them. No timing signal reaches the simulation.
var step_ms:=PackedFloat64Array()
var started:=0
var requested:=0
var actual:=0.
var p95:=0.
var average:=Vector4.ZERO
var _total:=Vector4.ZERO

func measure(speed:int,received:bool,ms:float,step_seconds:float,stages:=Vector4.ZERO):
	var now:=Time.get_ticks_usec()
	if speed!=requested:
		started=now
		requested=speed
		actual=0.
		p95=0.
		_total=Vector4.ZERO
		average=Vector4.ZERO
		step_ms.clear()
		return
	if not speed: return
	if received:
		step_ms.append(ms)
		_total+=stages
	var seconds:=(now-started)*.000001
	if seconds<2.: return
	actual=step_ms.size()*step_seconds/seconds
	average=_total/maxi(1,step_ms.size())
	_total=Vector4.ZERO
	step_ms.sort()
	p95=step_ms[floori(step_ms.size()*.95)] if not step_ms.is_empty() else 0.
	started=now
	step_ms.clear()
