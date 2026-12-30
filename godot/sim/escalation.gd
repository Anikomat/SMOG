extends RefCounted
## DEFCON numbers descend as readiness increases. First contact opens
## the pressure clock at 4. Off-map artillery is present even at 5.
const OPENING:=5
const CONTACT:=4
const HIGHEST:=1
const GATES:={"artillery":OPENING,"stand":3,"blizzard":2,"nuclear":HIGHEST}
const THRESHOLDS:=[0.,120.,330.,620.]
var level:=OPENING
var pressure:=0.
var first_contact:=-1
var changed:=-1

func permits(skill:String) -> bool:
	return level>=HIGHEST and level<=GATES.get(skill,0)

func engage(tick:int):
	if first_contact>=0 or level!=OPENING: return
	first_contact=tick
	level=CONTACT
	changed=tick

func progress() -> float:
	if level==OPENING: return 0.
	if level<=HIGHEST: return 1.
	var i:=CONTACT-level
	return clampf(inverse_lerp(THRESHOLDS[i],THRESHOLDS[i+1],pressure),0.,1.)

func step(b):
	if first_contact<0 or b.time<=first_contact or level<=HIGHEST: return
	var lead:=float(maxi(b.scores[0],b.scores[1]))/maxi(1,b.victory_target)
	var phase:=clampf(maxf(lead,float(b.time)/(b.time_limit if b.time_limit>0 else b.Maps.TIME_LIMIT)),0.,1.)
	pressure+=b.DT*(.14+.78*clampf(b.heat,0.,1.)+.38*phase)
	if pressure>=THRESHOLDS[CONTACT-level+1]:
		level-=1
		changed=b.time

func snapshot() -> Dictionary:
	return {"level":level,"progress":progress(),"changed":changed,"contact":first_contact}
