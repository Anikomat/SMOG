extends RefCounted
## Shared DEFCON clock. Contact is idempotent across all combat sources.
const THRESHOLDS:=[0.,120.,330.,620.]
var level:=5
var pressure:=0.
var first_contact:=-1
var changed:=-1
func engage(tick:int):
	if level!=5: return
	first_contact=tick
	changed=tick
	level=4

func progress() -> float:
	if level==5: return 0.
	if level==1: return 1.
	return clampf(inverse_lerp(THRESHOLDS[4-level],THRESHOLDS[5-level],pressure),0.,1.)

func step(b):
	if level==5: return
	if level>1 and b.time>first_contact:
		var lead:=float(maxi(b.scores[0],b.scores[1]))/maxi(1,b.victory_target)
		var phase:=clampf(maxf(lead,float(b.time)/b.Maps.TIME_LIMIT),0.,1.)
		pressure+=b.DT*(.14+.78*clampf(b.heat,0.,1.)+.38*phase)
		if pressure>=THRESHOLDS[5-level]:
			level-=1
			changed=b.time

func snapshot() -> Dictionary:
	return {"level":level,"progress":progress(),"changed":changed}
