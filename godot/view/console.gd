extends RefCounted
const Layout=preload("res://view/hud_layout.gd")

# Phosphor palette and three-line scan mask from the HTML console.
const DARK := Color("02080f")
const EDGE := Color("285368")
const AMBER := Color("ecaf5a")
const PLATE := Color("071823")
const LIGHT := Color("b1ebf2")
const ICONS := [
	["111101111","100101001","100101001","111101111","000000000","111101111","100101001","111101111"],
	["000111000","001111100","001111100","000111000","011111110","111111111","111111111","110000011"],
	["000000000","000110000","001111111","001111000","011111110","111111111","010101010","001111100"],
	["000010000","000111000","000111000","111111111","111111111","000111000","000111000","000010000"]]
# Eight-bit rows, doubled on the 12px console font's baseline.
const SYMBOLS := {
	"run":[128,224,248,254,248,224,128],
	"pause":[102,102,102,102,102,102,102],
	"again":[60,66,129,141,135,66,60],
	"newMap":[24,60,126,231,126,60,24],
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
var back: Texture2D
# Six columns, four rows per era. The first 21 roles use their ground
# catalogue ID, followed by fighter, interceptor and ground attack.
const PORTRAITS=preload("res://assets/portraits.png")
const CHIPS=preload("res://assets/chips.png")
const LARGE:=Vector2(144,82)
const SMALL:=Vector2(60,34)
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
	var img := Image.create(Layout.BAR,900,false,Image.FORMAT_RGB8)
	img.fill(PLATE)
	for y in range(0,900,3):
		img.fill_rect(Rect2i(0,y,Layout.BAR,1),Color("05141e"))
	for x in [0,2]:
		img.fill_rect(Rect2i(x,0,1,900),Color("32657a"))
	back=ImageTexture.create_from_image(img)
	var lines := Image.create(3,3,false,Image.FORMAT_RGBA8)
	lines.fill_rect(Rect2i(0,0,3,1),Color(0,0,0,.14))
	grain=ImageTexture.create_from_image(lines)
	img=Image.create(36,8,false,Image.FORMAT_RGBA8)
	for k in 4:
		for y in 8:
			for x in 9:
				if ICONS[k][y][x]=="1": img.set_pixel(k*9+x,y,Color.WHITE)
	keys=ImageTexture.create_from_image(img)

func bevel(c: CanvasItem,r: Rect2,lit: bool=false,hover: bool=false):
	var key := Vector4i(int(r.size.x),int(r.size.y),int(lit),int(hover))
	if not styles.has(key):
		var im := Image.create(key.x,key.y,false,Image.FORMAT_RGB8)
		var base := Color("30251a") if lit else PLATE
		var edge := AMBER if lit else EDGE
		im.fill(edge)
		im.fill_rect(Rect2i(1,1,key.x-2,key.y-2),base)
		for y in range(2,key.y-1,3):
			im.fill_rect(Rect2i(1,y,key.x-2,1),base.darkened(.16))
		if hover:
			im.fill_rect(Rect2i(1,1,key.x-2,key.y-2),Color("83deef"))
			im.fill_rect(Rect2i(2,2,key.x-4,key.y-4),base.lightened(.045))
		styles[key]=ImageTexture.create_from_image(im)
	c.draw_texture(styles[key],r.position.round())

func inset(c: CanvasItem,rect: Rect2):
	var r := Rect2(rect.position.round(),rect.size.round())
	c.draw_texture_rect(grain,r.grow(-1),true)

static func portrait_source(era:int,role:int,large:bool) -> Rect2:
	var size:=LARGE if large else SMALL
	var idx:=era*PER_ERA+role
	return Rect2(Vector2(idx%COLUMNS,idx/COLUMNS)*size,size)

func portrait(c:CanvasItem,r:Rect2,era:int,role:int):
	var large:=r.size.x>=LARGE.x and r.size.y>=LARGE.y
	var src:=portrait_source(era,role,large)
	# Each image was pixelated on its own native grid, so don't rescale it.
	var dest:=Rect2((r.get_center()-src.size*.5).floor(),src.size)
	c.draw_texture_rect_region(PORTRAITS if large else CHIPS,dest,src)

func icon(c: CanvasItem,at: Vector2,idx: int,active: bool):
	var rect := Rect2(at,Vector2(18,16))
	var src := Rect2(idx*9,0,9,8)
	c.draw_texture_rect_region(keys,Rect2(at+Vector2(1,1),rect.size),src,DARK)
	c.draw_texture_rect_region(keys,rect,src,AMBER if active else LIGHT)

