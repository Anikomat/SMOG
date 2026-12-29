extends RefCounted
# The cursor can measure own motion at a range without examining enemies.
const S=preload("res://sim/stability.gd")
const Squad=preload("res://sim/squad.gd")
const Pace=preload("res://sim/fire_pace.gd")

static func disturbance(f:Dictionary,j:int,m:Dictionary) -> Vector4:
	if f.members[j]>=0:
		var old:Vector3=f.history[j]
		var walk:Vector3=f.motion[j]
		return S.foot_load(m,f.pos[j],f.prev[j],Vector2(old.x,old.y),walk.x,walk.y)
	var gun:Vector4=f.actions[j]
	return S.vehicle_load(f.drive.get(f.squads[j],Vector3.ZERO),gun.y,gun.z)

static func placement(f:Dictionary,j:int) -> String:
	match int(f.site_marks[j].z):
		1: return "移射"
		2: return "选位"
		_: return "稳瞄"

# Read the assigned mount independently of the currently equipped weapon.
static func site_weapon(f:Dictionary,j:int,m:Dictionary) -> String:
	var w:Dictionary=m.weapons[f.site_slots[j]]
	return str(w.name).get_slice(" ",0)

static func pending(f:Dictionary,j:int) -> String:
	if f.site_marks.has(j) and f.site_marks[j].w>0.: return "待稳"
	var wait:Vector2i=f.braking.get(j,Vector2i.ZERO)
	return "待发 %.1fs"%(wait.y*Squad.DT) if wait.y>0 else ""

static func state(f:Dictionary,j:int,motion:Vector4) -> String:
	var wait:Vector2i=f.braking.get(j,Vector2i.ZERO)
	match wait.x:
		Pace.SLOW: return "减速"
		Pace.STOP: return "短停"
	if f.site_marks.has(j): return placement(f,j)
	if motion.x>.01: return "行进"
	if motion.w>.01 or motion.z>.01: return "转向"
	return "静止"

static func value(w:Dictionary,r:float) -> String:
	if w.mount==S.LAUNCHER: return "停车锁定"
	if w.indirect: return "散布 ×%.2f"%S.spread_factor(r)
	return "精度保留 %d%%"%roundi(100.*r)

static func card(ui,x:int,y:int,w:Dictionary):
	var r:=S.retention(w,Vector4(1,.58 if w.mount==S.ROTOR else 1.,0,0),w.range*.5)
	var text:String=S.NAME[w.mount]
	ui.label(x,y,text,ui.DIM)
	if w.mount==S.LAUNCHER:
		ui.label(x+70,y,"停车锁定",ui.GOLD)
		return
	ui.label(x+70,y,("全速飞行  半程" if w.mount==S.ROTOR else "平地全速  半程")+value(w,r),ui.DIM)
	if not w.indirect:
		for i in 10:
			ui.pixel_block(Rect2(x+245+i*7,y-8,5,5),(ui.CYAN if r>=.6 else ui.GOLD) if i<roundi(10*r) else Color("214251"))

static func live(ui,j:int,m:Dictionary,x:int,y:int):
	var f:Dictionary=ui.frame
	var w:Dictionary=m.weapons[f.equipment[j]%8]
	var motion:=disturbance(f,j,m)
	var r:=S.retention(w,motion,w.range*.5)
	var caption:=value(w,r)
	if w.mount!=S.LAUNCHER: caption="半程"+caption
	ui.label(x,y,S.NAME[w.mount],ui.CYAN)
	ui.label(x+68,y,caption,ui.GOLD if r<.6 or w.mount==S.LAUNCHER else ui.LIGHT)
	ui.label(x+214,y,state(f,j,motion),ui.GOLD if f.braking.has(j) or f.site_marks.has(j) else ui.DIM)
