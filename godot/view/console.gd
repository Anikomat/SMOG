extends RefCounted
const Bomber=preload("res://view/bomber.gd")
const Layout=preload("res://view/hud_layout.gd")

# Console chrome uses the field palette. Unit art retains its own colours.
const Style=preload("res://view/interface_style.gd")
const DARK := Color("050d14")
const EDGE := Style.EDGE
const AMBER := Style.AMBER
const PLATE := Style.SCREEN
const LIGHT := Style.WHITE
var scans:=true
var pulp:Texture2D
# 13x10 hand-drawn branch insignia. Two-bit pixels give each a bevel.
const ICONS := [
	["0000222220000","0002111112000","0021111111200","0211111111120","0222222222220",
	 "0002121212000","0002111112000","0022011102200","0211222221120","2211111111122"],
	["0000220000000","0002112000022","0021111222211","0021111200000","0222222222000",
	 "2111111111200","0222222222220","2111111111112","0210121210120","0022222222200"],
	["0000000000222","0000000022112","0000002211200","0000221120000","0022112000000",
	 "0211200000000","0222200000000","2111122220000","2101120112220","0222200001122"],
	["0000002000000","0000021200000","0000021200000","0000221220000","0022111112200",
	 "2211111111122","2200021200022","0000021200000","0000211120000","0002202022000"]]
# Eight-bit rows, doubled on the 12px console font's baseline.
const SYMBOLS := {
	"run":[128,224,248,254,248,224,128],
	"pause":[102,102,102,102,102,102,102],
	"again":[60,66,129,141,135,66,60],
	"control":[24,60,126,255,102,60,24],
	"move":[128,224,248,254,240,152,12],
	"advance":[24,60,102,195,24,60,102],
	"flank":[127,3,19,56,124,16,16],
	"idle":[126,126,126,126,126,126,126],
	"retreat":[17,51,102,204,102,51,17]
}
# Tactical signs are tiny one-bit stamps with a shared frame.
const SIGNS := [
	[255,129,66,36,24,36,66,129,255],
	[255,66,36,90,189,90,36,66,255],
	[255,0,60,66,129,66,60,0,255],
	[255,3,6,12,24,48,96,192,255],
	[255,0,24,60,60,24,0,0,255],
	[255,24,24,126,126,24,24,0,255],
	[255,0,60,66,12,0,8,0,255],
	# Roster symbols for rotary aviation, anti-aircraft guns and missiles.
	[255,0,126,24,93,190,14,0,255],
	[255,0,66,36,24,60,66,129,255],
	[255,24,60,90,24,24,60,0,255]]
var signs := []
var symbols := {}
var grain: Texture2D
# Six columns, four rows per era. The first 21 roles use their ground
# catalogue ID, followed by fighter, interceptor and ground attack.
const NATO=preload("res://assets/nato_cards.png")
const PORTRAITS=preload("res://assets/unit_focus.png")
const CHIPS=preload("res://assets/unit_cards.png")
const LARGE:=Vector2(144,82)
const SMALL:=Vector2(60,34)
const CARD:=Vector2(60,46)
const COLUMNS:=6
const PER_ERA:=24
var keys: Texture2D
var styles := {}

func _init():
	for rows in SIGNS:
		var glyph := Image.create(18,9,false,Image.FORMAT_RGBA8)
		for y in 9:
			for x in 8:
				if rows[y]&(128>>x): glyph.fill_rect(Rect2i(1+x*2,y,2,1),Color.WHITE)
			glyph.set_pixel(0,y,Color.WHITE)
			glyph.set_pixel(17,y,Color.WHITE)
		signs.append(ImageTexture.create_from_image(glyph))
	for key in SYMBOLS:
		var icon_image:=Image.create(8,7,false,Image.FORMAT_RGBA8)
		for y in 7:
			for x in 8:
				if SYMBOLS[key][y]&(128>>x): icon_image.set_pixel(x,y,Color.WHITE)
		symbols[key]=ImageTexture.create_from_image(icon_image)
	var lines:=Image.create(4,4,false,Image.FORMAT_RGBA8)
	lines.fill_rect(Rect2i(0,0,4,1),Color(0,0,0,.14))
	grain=ImageTexture.create_from_image(lines)
	var img:=Image.create(52,10,false,Image.FORMAT_RGBA8)
	for k in 4:
		for y in 10:
			for x in 13:
				var pixel:=int(ICONS[k][y][12-x])
				if pixel: img.set_pixel(k*13+x,y,Color.WHITE if pixel==2 else Color("b4c6cc"))
	keys=ImageTexture.create_from_image(img)

func set_scans(on:bool):
	if scans!=on:
		scans=on
		styles.clear()

func bevel(c:CanvasItem,r:Rect2,lit:=false,hover:=false):
	# Cache the face of each key, with hard stops at its edges.
	var key:=Vector4i(int(r.size.x),int(r.size.y),int(lit),int(hover))
	if not styles.has(key):
		var im:=Image.create(key.x,key.y,false,Image.FORMAT_RGBA8)
		var base:=Color("453420") if lit else (Color("26485f") if hover else Style.PANEL)
		var edge:=AMBER if lit else (Style.WHITE if hover else EDGE)
		im.fill(DARK)
		im.fill_rect(Rect2i(0,0,key.x,key.y-1),base)
		if scans:
			for y in range(3,key.y-1,4):
				im.fill_rect(Rect2i(1,y,key.x-2,1),base.darkened(.16))
		im.fill_rect(Rect2i(0,0,key.x,1),edge)
		im.fill_rect(Rect2i(0,1,1,key.y-2),edge)
		im.fill_rect(Rect2i(key.x-1,1,1,key.y-2),DARK)
		if lit or hover:
			for x in [0,key.x-2]:
				im.fill_rect(Rect2i(x,1,2,key.y-2),edge)
				im.fill_rect(Rect2i(x if x==0 else x-3,key.y-2,5,2),edge)
		styles[key]=ImageTexture.create_from_image(im)
	c.draw_texture(styles[key],r.position.round())

func inset(c:CanvasItem,rect:Rect2):
	if scans:c.draw_texture_rect(grain,rect.grow(-1),true)

func housing(c,r:Rect2):
	c.pixel_block(r,DARK)
	c.pixel_block(r.grow(-1),Color("273339"))
	c.pixel_block(Rect2(r.position+Vector2(2,1),Vector2(r.size.x-4,1)),Color("607073"))
	c.pixel_block(r.grow(-3),PLATE)

func rail(c):
	var x:=int(Layout.FIELD.x)
	housing(c,Rect2(0,4,x,38))
	housing(c,Rect2(x,0,Layout.BAR,Layout.WINDOW.y))
	inset(c,Rect2(x+3,4,Layout.BAR-6,Layout.WINDOW.y-8))

func sheet(c,r:Rect2):
	if not pulp:
		var rng:=RandomNumberGenerator.new()
		rng.seed=1991
		var im:=Image.create(128,128,false,Image.FORMAT_RGBA8)
		for j in 128:
			for i in 128:
				var k:=rng.randi_range(0,4)
				im.set_pixel(i,j,Style.PAPER.darkened(k*.014))
		pulp=ImageTexture.create_from_image(im)
	c.pixel_block(Rect2(r.position+Vector2(4,5),r.size),Color("362e1e"))
	c.pixel_block(Rect2(r.position+Vector2(2,3),r.size),Color("ac976b"))
	c.draw_texture_rect(pulp,r,true)
	c.pixel_block(Rect2(r.position,Vector2(r.size.x,1)),Color("f5e8c8"))

func folio(c,formations:bool):
	var spine:=651 if formations else 716
	c.pixel_block(Rect2(283,142,882,630),Color("070a0cbc"))
	c.pixel_block(Rect2(279,133,882,632),Color("342e22"))
	c.pixel_block(Rect2(281,135,878,626),Color("434e48") if formations else Style.CLOTH)
	for x in range(289,1150,10):
		for y in [140,756]:c.pixel_block(Rect2(x,y,6,1),Color("aa9f74"))
	sheet(c,Rect2(295,150,845,48))
	sheet(c,Rect2(295,204,spine-307,538))
	sheet(c,Rect2(spine+10,204,1129-spine,538))
	c.pixel_block(Rect2(spine-3,206,7,534),Color("292a21"))
	c.pixel_block(Rect2(spine-2,206,2,534),Color("958e74"))
	for y in [252,287,605,640]:
		for x in [spine-16,spine+15]:
			c.pixel_block(Rect2(x-3,y-3,7,8),Color("514839"))
			c.pixel_block(Rect2(x-2,y-2,5,6),Color("202320"))
		c.pixel_block(Rect2(spine-16,y-1,32,5),Color("56564c"))
		c.pixel_block(Rect2(spine-16,y,32,2),Color("d8d2ba"))
	for x in [350,995]:
		c.pixel_block(Rect2(x,132,64,22),Color("252820"))
		c.pixel_block(Rect2(x+1,146,62,6),Color("7d8176"))
		c.pixel_block(Rect2(x+1,146,62,1),Color("e8e1c0"))

func stamp(c,r:Rect2,title:String,action:String,value:=0,selected:=false):
	var hot:bool=r.has_point(c.cursor)
	var tone:=Style.RED if selected or hot else Style.BLUE
	c.buttons.append([r,action,value])
	if hot:c.pixel_block(r,Style.HOVER)
	if selected or hot or action in ["map_start","kit_add","kit_new"]:
		c.pixel_block(r,tone,false,2)
		if selected:c.pixel_block(r.grow(-4),tone,false)
	var at:=Vector2(r.position.x,r.get_center().y+4).round()
	c.draw_string(Style.FACE,at,title,HORIZONTAL_ALIGNMENT_CENTER,r.size.x,12,tone)

func circle(c,at:Vector2,radius:Vector2,tint:Color):
	var prev:=at+Vector2(radius.x,-1)
	for i in range(1,16):
		var t:=TAU*i/14.
		var pt:=at+Vector2(cos(t),sin(t))*radius
		pt.y-=.09*(pt.x-at.x)
		c.pixel_trace(prev,pt,tint,2)
		prev=pt

static func card_source(era:int,role:int) -> Rect2:
	var idx:=era*PER_ERA+role
	return Rect2(Vector2(idx%COLUMNS,idx/COLUMNS)*CARD,CARD)

static func portrait_source(era:int,role:int,large:bool,nato:=false) -> Rect2:
	if nato:
		var cell:=Vector2(role%5,5*era+role/5)
		if large:return Rect2(cell*LARGE,LARGE)
		return Rect2(cell*CARD+Vector2(0,15*LARGE.y)+(CARD-SMALL)*.5,SMALL)
	if not large:
		var card:=card_source(era,role)
		return Rect2(card.position+(CARD-SMALL)*.5,SMALL)
	var idx:=era*PER_ERA+role
	return Rect2(Vector2(idx%COLUMNS,idx/COLUMNS)*LARGE,LARGE)

func portrait(c:CanvasItem,r:Rect2,era:int,role:int,nato:=false):
	if role==PER_ERA and not nato:
		Bomber.portrait(c,r,era)
		return
	var large:=r.size.x>=LARGE.x and r.size.y>=LARGE.y
	var src:=portrait_source(era,role,large,nato)
	# Each image was pixelated on its own native grid, so don't rescale it.
	var dest:=Rect2((r.get_center()-src.size*.5).floor(),src.size)
	c.draw_texture_rect_region(NATO if nato else (PORTRAITS if large else CHIPS),dest,src)

func icon(c: CanvasItem,at: Vector2,idx: int,active: bool):
	var rect:=Rect2(at,Vector2(26,20))
	var src:=Rect2(idx*13,0,13,10)
	c.draw_texture_rect_region(keys,Rect2(at+Vector2(1,1),rect.size),src,DARK)
	c.draw_texture_rect_region(keys,rect,src,AMBER if active else LIGHT)
	for row in 10:
		c.draw_rect(Rect2(at+Vector2(0,row*2+1),Vector2(26,1)),Color(.01,.06,.08,.12))

# Cards are baked together. Switching tabs and eras never reads back an
# atlas, resizes an Image or uploads a texture from the draw callback.
func plate(c:CanvasItem,at:Vector2,era:int,role:int,nato:=false):
	if nato:
		var src:=portrait_source(era,role,false,true).grow_individual(0,6,0,6)
		c.draw_texture_rect_region(NATO,Rect2(at,CARD),src)
		return
	if role==PER_ERA:
		Bomber.portrait(c,Rect2(at,CARD),era)
		return
	c.draw_texture_rect_region(CHIPS,Rect2(at,CARD),card_source(era,role))
