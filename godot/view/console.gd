extends RefCounted
const Layout=preload("res://view/hud_layout.gd")

# Console chrome uses the field palette. Unit art retains its own colours.
const DARK := Color("02080f")
const EDGE := Color("285368")
const AMBER := Color("ecaf5a")
const PLATE := Color("071823")
const LIGHT := Color("b1ebf2")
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
var plates:={}
var print_source:Image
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
	img=Image.create(52,10,false,Image.FORMAT_RGBA8)
	for k in 4:
		for y in 10:
			for x in 13:
				var pixel:=int(ICONS[k][y][x])
				if pixel: img.set_pixel(k*13+x,y,Color.WHITE if pixel==2 else Color("b4c6cc"))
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
	var rect:=Rect2(at,Vector2(26,20))
	var src:=Rect2(idx*13,0,13,10)
	c.draw_texture_rect_region(keys,Rect2(at+Vector2(1,1),rect.size),src,DARK)
	c.draw_texture_rect_region(keys,rect,src,AMBER if active else LIGHT)

# A smaller field print for the purchase grid. Keep the original plate for
# inspection and the roster. Cache a native 2x-nearest texture per model.
static func print_pixel(image:Image,x:int,y:int) -> Color:
	var center:=image.get_pixel(x,y)
	# Restore short high-contrast edges (weapons, tyres and faces) lost
	# to reduction, with a capped luminance change and no common tint.
	if x==0 or x==29 or y==0 or y==16: return center
	var around:=(image.get_pixel(x-1,y)+image.get_pixel(x+1,y)+image.get_pixel(x,y-1)+image.get_pixel(x,y+1))*.25
	var correction:=clampf((center.get_luminance()-around.get_luminance())*.48,-.095,.095)
	return (center+Color(correction,correction,correction,0.)).clamp()

func plate(c:CanvasItem,at:Vector2,era:int,role:int):
	var key:=era*PER_ERA+role
	if not plates.has(key):
		if not print_source: print_source=CHIPS.get_image()
		var pic:=print_source.get_region(Rect2i(portrait_source(era,role,false)))
		pic.resize(30,17,Image.INTERPOLATE_BILINEAR)
		# Preserve the distinct uniforms, paint colours and skies. Extend
		# the sky and foreground for the price and caption without stretching.
		pic.adjust_bcs(1.02,1.21,1.52)
		var plate_image:=Image.create(30,23,false,Image.FORMAT_RGB8)
		for y in 23:
			for x in 30:
				var sample:=print_pixel(pic,x,clampi(y-3,0,16))
				var shade:=maxf(0.,(y-16)*.145)+maxf(0.,(4-y)*.11)
				var vignette:=pow(absf((x-14.5)/15.),3.)*.20
				plate_image.set_pixel(x,y,sample.darkened(minf(1.,shade+vignette)))
		plates[key]=ImageTexture.create_from_image(plate_image)
	c.draw_texture_rect(plates[key],Rect2(at,Vector2(60,46)),false)
