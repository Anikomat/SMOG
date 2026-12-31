extends SceneTree
## Offline UI pass. Keep the reviewed neural atlases intact. Run from the
## repository root with godot --headless --path godot --script ../work/portraits/monitor.gd
const DIR:="res://../work/portraits/"
const MASK:="monitor_masks.png"
const FULL:=Vector2i(144,82)
const CHIP:=Vector2i(60,34)
const PLATE:=Vector2i(60,46)
const GRID:=Vector2i(6,12)

func _init():
	quit(build())

static func read_image(file:String) -> Image:
	return Image.load_from_file(ProjectSettings.globalize_path(file).simplify_path())

static func save_image(pic:Image,file:String) -> int:
	return pic.save_png(ProjectSettings.globalize_path(file).simplify_path())

static func anchor(slot:int) -> Vector2i:
	return Vector2i(slot%6,slot/6)

# The one-time extraction requires the reviewed local BiRefNet layers.
# The resulting compact single-channel atlas also supports clean checkouts.
func extract() -> bool:
	var sources:Array=JSON.parse_string(FileAccess.get_file_as_string(DIR+"local/publish/results.json"))
	var selection:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(DIR+"selection.json"))
	if sources.size()!=72: return false
	var atlas:=Image.create(864,984,false,Image.FORMAT_L8)
	for i in 72:
		var src:Dictionary=sources[i]
		if src.slot!=i or src.sizes!=selection.cards[i].hashes.grids: return false
		var img:=read_image(DIR+"local/cutouts/"+src.source)
		if img==null: return false
		img.convert(Image.FORMAT_L8)
		img.resize(144,82,Image.INTERPOLATE_LANCZOS)
		atlas.blit_rect(img,Rect2i(Vector2i.ZERO,FULL),anchor(i)*FULL)
	return save_image(atlas,DIR+MASK)==OK

# The shop is on the right. All faces, noses, and weapon barrels look inwards.
# Align the line of the tracks across different focal lengths. Give aircraft
# a common glide angle; keep the long barrels and both tips of the wings in frame.
static func sample_pose(p:Vector2,role:int,era:int) -> Vector2:
	var src:=Vector2(1.-p.x,p.y)-Vector2(.5,.5)
	if role in [0,6,7]:
		src.x=src.x*.96+.013
		src.y=src.y*.95+.017
	elif role>=21:
		var roll:float=[.42,.23,.29][role-21]
		if era==1 and role==23: roll=.23
		src.y+=src.x*roll+.078
		src.x-=src.y*roll*.24
	elif role==18:
		src.y+=src.x*.22+.045
	elif role in [4,14,15]:
		src.y-=src.x*.11
	elif role in [5,17,19,20]:
		src.y+=src.x*.06+.032
	else:
		src.y+=src.x*.055
		src.y=src.y*.97+.068
	return (src+Vector2(.5,.5)).clampf(0.,.99999)

static func tex(img:Image,x:int,y:int) -> Color:
	return img.get_pixel(clampi(x,0,img.get_width()-1),clampi(y,0,img.get_height()-1))

# Only soften the scenery. The local edge and the small bright return on
# silhouettes keep barrels, antennas, goggles and road wheels distinct.
func printed(art:Image,matte:Image,slot:int,big:bool) -> Image:
	var src:=FULL if big else CHIP
	var size:=src/2
	var colors:=Image.create(size.x,size.y,false,Image.FORMAT_RGB8)
	var alpha:=Image.create(size.x,size.y,false,Image.FORMAT_L8)
	matte.resize(src.x,src.y,Image.INTERPOLATE_LANCZOS)
	for y in size.y:
		for x in size.x:
			var center:=(Vector2(x,y)+Vector2(.5,.5))/Vector2(size)
			var p:=sample_pose(center,slot%24,slot/24)
			var at:=Vector2i((p*Vector2(src)-Vector2.ONE).round()).clamp(Vector2i.ZERO,src-Vector2i(2,2))
			var c:=Color(0,0,0,0)
			var a:=0.
			for j in 2:
				for i in 2:
					c+=art.get_pixel(at.x+i,at.y+j)
					a+=matte.get_pixel(at.x+i,at.y+j).r
			colors.set_pixel(x,y,c*.25)
			alpha.set_pixel(x,y,Color(a*.25,a*.25,a*.25))
	colors.adjust_bcs(1.035,1.13,1.34)
	var out_size:=FULL if big else PLATE
	var result:=Image.create(out_size.x,out_size.y,false,Image.FORMAT_RGB8)
	for y in out_size.y/2:
		var sy:=clampi(y if big else y-3,0,size.y-1)
		for x in size.x:
			var uv:=(Vector2(x,sy)+Vector2(.5,.5))/Vector2(size)
			var center:=colors.get_pixel(x,sy)
			var a:=alpha.get_pixel(x,sy).r
			var near:=0.
			var kernel:=Color(0,0,0,0)
			for dir:Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				var rx:=x+dir.x
				var ry:=sy+dir.y
				near=maxf(near,tex(alpha,rx,ry).r)
				kernel+=tex(colors,rx,ry)*.25
			var subject:=smoothstep(.02,.68,a)
			var blur:=.52*(1.-subject)
			var color:=center.lerp(kernel,blur)
			color=color.lerp(Color(.96,.96,.96),.035*subject)
			var detail:=clampf((center.get_luminance()-kernel.get_luminance())*.52,-.095,.105)*subject
			color+=Color(detail,detail,detail,0.)
			var edge:=smoothstep(.08,.80,near-a)*(1.-subject)
			var vignette:=pow((uv-Vector2(.5,.47)).length(),2.)*.61
			color=color.darkened(vignette+.095*(1.-subject)+edge*.35)
			if not big:
				var shade:=.72*smoothstep(15.,22.,y)+.43*(1.-smoothstep(0.,5.,y))
				color=color.darkened(shade)
			# One logical sample per pair, +7/-8 percent. Stationary lines
			# are applied before the price, caption, counters and selection.
			for line in 2:
				var row:=(color*(1.07 if line==0 else .92)).clamp()
				result.set_pixel(x*2,y*2+line,row)
				result.set_pixel(x*2+1,y*2+line,row)
	return result

func build() -> int:
	if "--extract" in OS.get_cmdline_user_args() and not extract(): return 1
	var masks:=read_image(DIR+MASK)
	if not masks or masks.get_size()!=FULL*GRID: return 1
	for big in [false,true]:
		var base:=read_image("res://assets/"+("portraits.png" if big else "chips.png"))
		var size:=FULL if big else CHIP
		var target:=FULL if big else PLATE
		var sheet:=Image.create(target.x*6,target.y*12,false,Image.FORMAT_RGB8)
		if not base or base.get_size()!=size*GRID: return 1
		for slot in 72:
			var pos:=anchor(slot)
			var pic:=printed(base.get_region(Rect2i(pos*size,size)),masks.get_region(Rect2i(pos*FULL,FULL)),slot,big)
			sheet.blit_rect(pic,Rect2i(Vector2i.ZERO,target),pos*target)
		var file:="res://assets/"+("unit_focus.png" if big else "unit_cards.png")
		if save_image(sheet,file)!=OK: return 1
		print("72 models ",file," ",sheet.get_size())
	return 0
