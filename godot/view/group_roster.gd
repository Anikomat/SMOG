extends RefCounted
# Friendly order of battle, derived from one immutable session snapshot.
# SKU is stable across procurement era changes. A soldier is not a squad.
const X:=12
const BOTTOM:=880
const WIDTH:=254
const ROW:=20
const PAGE:=8
const TOP:=45
const HEAD:=24
const GROUP_LEFT:=X+WIDTH+42
const CENTERS:=[119,167,201,235]
const COLUMNS:=["前线/满编","待入","轮换","缺编"]
const ERA=preload("res://sim/eras.gd")

var area:=Rect2()
var rows:Array=[]
var totals:={}
var selected:=[]
var group_count:=0
var page:=0
var folded:=true
var dirty:=true
var title:=""
var pages:=1

static func empty(sku:int) -> Dictionary:
	return {"sku":sku,"front":0,"target":0,"pending":0,"away":0,"missing":0,"people":0,"seats":0}

static func entry(book:Dictionary,sku:int) -> Dictionary:
	if not book.has(sku): book[sku]=empty(sku)
	return book[sku]

func rebuild(f:Dictionary,ids:Array,models:Array):
	if selected!=ids:
		selected=ids.duplicate()
		page=0
	dirty=false
	var book:={}
	var chosen:={}
	for id in ids: chosen[id]=true
	totals=empty(-1)
	group_count=0
	var mounted:=0
	var housed:=0
	title=""
	for g in f.groups:
		if g.team!=0 or not chosen.has(g.id): continue
		group_count+=1
		title="编制  %02d  %s"%[g.number,g.label]
		# Determine service and crew numbers per model. Snapshot rows for the
		# surviving members of a squad are contiguous, one row for a vehicle.
		var away:={}
		var staging:={}
		var crew:Dictionary=g.get("carried",{}).duplicate()
		mounted+=g.get("mounted",0)
		housed+=g.get("housed",0)
		var prev:=-1
		for j in range(g.first,g.end):
			var sid:int=f.squads[j]
			if sid==prev: continue
			prev=sid
			var sku:int=f.equipment[j]/8
			if f.states[j]!=0: away[sku]=away.get(sku,0)+1
			elif f.get("staging",{}).has(sid): staging[sku]=staging.get(sku,0)+1
			crew[sku]=crew.get(sku,0)+f.headcounts[j]
		var plan:={}
		for raw in g.roster:
			var sku:=int(raw)
			plan[sku]=plan.get(sku,0)+1
		for sku in g.deployed.size():
			var deployed:int=g.deployed[sku]
			var pending:int=g.pending[sku]
			var target:=maxi(plan.get(sku,0),deployed+pending)
			if target==0: continue
			var r:=entry(book,sku)
			var service:int=away.get(sku,0)
			r.target+=target
			r.away+=service
			r.front+=deployed-service-staging.get(sku,0)
			r.pending+=pending+staging.get(sku,0)
			r.missing+=target-deployed-pending
			r.people+=crew.get(sku,0)
			r.seats+=target*int(models[sku].seats)
	if group_count>1: title="编制  已选 %d 群合计"%group_count
	if mounted or housed:
		title="编制  %02d"% (ids[0]+1) if group_count==1 else "编制  %d群"%group_count
		if mounted: title+="   乘车%d"%mounted
		if housed: title+="   驻楼%d"%housed
	# Keep families together. Never shuffle rows when a squad takes losses.
	rows=book.values()
	rows.sort_custom(func(a,b):
		var left:Dictionary=models[a.sku]
		var right:Dictionary=models[b.sku]
		return order(left)<order(right))
	for r in rows:
		for key in ["target","front","pending","away","missing","people","seats"]: totals[key]+=r[key]
	pages=maxi(1,ceili(rows.size()/float(PAGE)))
	page=clampi(page,0,pages-1)

static func order(m:Dictionary) -> int:
	var family:int=m.k if m.id<18 else 6+(int(m.id)-18)
	return 1000*family+3*int(m.id)+int(m.era)

func prepare(ui):
	if ui.air_mode or ui.big_map or ui.popup!="":
		area=Rect2()
		return
	if dirty or selected!=ui.selected: rebuild(ui.frame,ui.selected,ui.session.data.units)
	if not group_count:
		area=Rect2()
		return
	var h:=HEAD
	if not folded: h=HEAD+23 if rows.is_empty() else TOP+mini(PAGE,rows.size())*ROW+25
	area=Rect2(X,BOTTOM-h,WIDTH,h)

func change(ui,direction:int):
	if direction==0: folded=not folded
	else: page=clampi(page+direction,0,pages-1)
	prepare(ui)
	ui.queue_redraw()

func handle(ui,event:InputEventMouseButton) -> bool:
	if ui.air_mode or ui.big_map or ui.popup!="" or ui.menu>=0 or ui.card_drag>=0 or ui.drag>=0: return false
	if not event.pressed or not area.has_point(event.position): return false
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN:
			if not folded: change(ui,1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1)
		MOUSE_BUTTON_LEFT:
			for b in ui.reversed_buttons():
				if b[1]=="group_roster" and b[0].has_point(event.position):
					change(ui,b[2])
					return true
			if event.position.y<area.position.y+HEAD: change(ui,0)
	# The table must not start a map order, selection box, pan or zoom.
	return true

static func centered(ui,x:int,y:int,s:String,color:Color):
	ui.label(x-s.length()*3,y,s,color)

static func counts(ui,y:int,r:Dictionary):
	var field_color:Color=ui.GREEN if r.front==r.target else (ui.RED if r.missing else ui.LIGHT)
	centered(ui,X+CENTERS[0],y,"%d/%d"%[r.front,r.target],field_color)
	for j in 3:
		var n:int=[r.pending,r.away,r.missing][j]
		centered(ui,X+CENTERS[j+1],y,str(n) if n else "-",[ui.GOLD,ui.CYAN,ui.RED][j] if n else Color("426575"))

func draw(ui):
	if not area.has_area(): return
	var y:=int(area.position.y)
	ui.box(area,ui.INK,Color("468594"))
	ui.pixel_block(Rect2(X+4,y+5,3,14),ui.GOLD)
	ui.label(X+12,y+17,title,ui.GOLD,12,137 if pages>1 and not folded else 206)
	if pages>1 and not folded:
		ui.btn(X+151,y+3,20,18,"<","group_roster",-1)
		centered(ui,X+186,y+16,"%d/%d"%[page+1,pages],ui.LIGHT)
		ui.btn(X+201,y+3,20,18,">","group_roster",1)
	ui.btn(X+227,y+3,22,18,"^" if folded else "-","group_roster",0,folded)
	if folded: return
	ui.pixel_block(Rect2(X+5,y+23,WIDTH-10,1),Color("315468"))
	if rows.is_empty():
		ui.label(X+12,y+39,"空群   点击右侧单位卡增编",ui.DIM)
		return
	ui.label(X+30,y+39,"型号",ui.DIM)
	for i in 4:
		ui.label(X+CENTERS[i]-[27,12,12,12][i],y+39,COLUMNS[i],ui.DIM)
	var hovered:Dictionary={}
	for i in mini(PAGE,rows.size()-page*PAGE):
		var r:Dictionary=rows[page*PAGE+i]
		var model:Dictionary=ui.session.data.units[r.sku]
		var line:=y+TOP+i*ROW
		var rect:=Rect2(X+4,line,WIDTH-8,ROW)
		var hover:bool=rect.has_point(ui.cursor) and ui.drag<0 and ui.card_drag<0
		if hover:
			hovered=r
			ui.pixel_block(rect,Color("184152"))
		elif i%2==0: ui.pixel_block(rect,Color("0b2432"))
		var sign:int=7+int(model.id)-18 if model.id>=18 else int(model.k)
		ui.draw_texture(ui.skin.signs[sign],Vector2(X+8,line+6),ui.CYAN if r.front else ui.DIM)
		ui.label(X+30,line+14,model.name,ui.LIGHT if r.front or r.pending else ui.DIM,12,62)
		counts(ui,line+14,r)
	var footer:=BOTTOM-24
	ui.pixel_block(Rect2(X+5,footer,WIDTH-10,1),Color("315468"))
	if hovered.is_empty():
		ui.label(X+30,footer+16,"合计",ui.GOLD)
		counts(ui,footer+16,totals)
	else:
		var model:Dictionary=ui.session.data.units[hovered.sku]
		ui.label(X+10,footer+16,ERA.LABELS[model.era]+"  "+model.role,ui.CYAN,12,126)
		ui.label(X+130,footer+16,"编制人员  %d/%d"%[hovered.people,hovered.seats],ui.LIGHT)
