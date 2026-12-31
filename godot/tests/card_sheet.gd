extends SceneTree
# Native catalogue proof. Compare the actual screen pixels to both imported
# sheets to catch offsets, wrong-era IDs, scaling or neighbouring tile bleed.
const Capture=preload("res://tests/capture.gd")
const CardSkin=preload("res://view/console.gd")

class Catalogue extends "res://view/main.gd":
	const DISPLAY:=[0,6,7,1,9,8, 3,12,13,10,2,11, 5,17,16,14,4,15, 19,20,18,21,22,23]
	var examples:=[]
	var overview:=false

	func gallery():
		pixel_block(Rect2(0,0,1440,900),Color("07141e"))
		label(63,66,"SMOG",LIGHT,24)
		label(192,62,"/   兵种图鉴     72",GOLD)
		for branch in 4:
			var x:=60+branch*338
			skin.icon(self,Vector2(x,110),branch,true)
			label(x+38,125,Market.NAMES[branch],LIGHT)
			pixel_block(Rect2(x,144,287,1),Color("305263"))
			for e in 3:
				label(x+96*e+20,172,Era.LABELS[e],DIM)
				for i in Market.PAGES[branch].size():
					var role:int=Market.PAGES[branch][i]
					var model:Dictionary=Battle.Catalog.jet(role-Era.COUNT,e) if role>=Era.COUNT else session.data.units[Era.sku(role,e)]
					var r:=Rect2(x+96*e,190+i*64,64,50)
					Market.paint(self,r,e,role,model.name,model.price,false,0,0,false)
			var sample:int=[0,2,15,22][branch]
			var target:=Rect2(x,748,144,82)
			pixel_block(target.grow(1),Color("426579"),false)
			skin.portrait(self,target,1,sample)
			var value:Dictionary=Battle.Catalog.jet(sample-Era.COUNT,1) if sample>=Era.COUNT else session.data.units[Era.sku(sample,1)]
			label(x+163,790,value.name,LIGHT)
			label(x+163,810,value.role,GOLD)


	func _draw():
		if overview:
			gallery()
			return
		examples.clear()
		pixel_block(Rect2(0,0,1440,900),Color("040e16"))
		label(43,55,"SMOG",LIGHT,24)
		label(133,54,"/   "+Era.LABELS[era],GOLD,24)
		label(305,51,"UNIT CARDS    /    24",CYAN)
		label(1100,51,"144 x 82     /     60 x 34",DIM)
		label(1323,51,"%02d  /  03"%(era+1),GOLD)
		pixel_block(Rect2(43,76,1354,1),Color("376577"))
		for j in DISPLAY.size():
			var role:int=DISPLAY[j]
			var aircraft:=role>=Era.COUNT
			var model:Dictionary=Battle.Catalog.jet(role-Era.COUNT,era) if aircraft else session.data.units[Era.sku(role,era)]
			var p:=Vector2(43+227*(j%6),102+190*(j/6))
			skin.bevel(self,Rect2(p,Vector2(219,169)))
			label(p.x+6,p.y+27,model.name,LIGHT,24)
			label(p.x+191,p.y+22,"%02d"%(j+1),DIM)
			for big in [true,false]:
				var dest:=Rect2(p+(Vector2(6,41) if big else Vector2(153,65)),skin.LARGE if big else skin.SMALL)
				pixel_block(dest.grow(1),Color("356073"),false)
				if aircraft: skin.portrait(self,dest,era,role)
				else: portrait(dest,model)
				examples.append([dest,role,big,model.name])
			pixel_block(Rect2(p.x+6,p.y+135,207,1),Color("285368"))
			label(p.x+7,p.y+156,model.role,CYAN)
			var cost:="$%d"%model.price
			label(p.x+212-font.get_string_size(cost,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x,p.y+156,cost,GOLD)
		label(44,880,"SMOG   /   %s"%Era.LABELS[era],DIM)
		pixel_block(Rect2(188,875,1209,1),Color("285368"))

var errors:=0
var checks:=0

func check(value:bool,what:String):
	checks+=1
	if value: return
	printerr("FAIL ",what)
	errors+=1

func _init():
	call_deferred("run")

func run():
	var graphics:=DisplayServer.get_name()!="headless"
	var ui:=Catalogue.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	ui.field.visible=false
	# Compare the raw atlas, before the screen's position-dependent CRT filter.
	for child in ui.get_children():
		if child is ColorRect and child.material is ShaderMaterial and child.material.shader==preload("res://view/glass.gdshader"):
			child.visible=false
	var unique:=[{},{}]
	var art:=[CardSkin.CHIPS.get_image(),CardSkin.PORTRAITS.get_image()]
	for e in 3:
		ui.era=e
		ui.queue_redraw()
		await process_frame
		if graphics: await RenderingServer.frame_post_draw
		var photo:Image=root.get_texture().get_image() if graphics else null
		for role in 24:
			for big in [false,true]:
				var size:=CardSkin.LARGE if big else CardSkin.SMALL
				var grid:=CardSkin.portrait_source(e,role,big)
				var atlas:Image=art[int(big)]
				check(grid.position==Vector2(role%6,4*e+role/6)*(size if big else CardSkin.CARD)+(Vector2.ZERO if big else Vector2(0,6)) and grid.size==size,"catalogue index")
				var thumb:=atlas.get_region(Rect2i(grid))
				var key:=hash(thumb.get_data())
				check(not unique[int(big)].has(key) and not thumb.is_invisible(),"distinct pictures %d %d"%[e,role])
				unique[int(big)][key]=true
		if not graphics: continue
		check(ui.examples.size()==48,"all portraits visible")
		for item in ui.examples:
			var slot:Rect2=item[0]
			var src:=CardSkin.portrait_source(e,item[1],item[2])
			var atlas:Image=art[int(item[2])]
			var error:=0.
			for y in range(0,int(slot.size.y),3):
				for x in range(0,int(slot.size.x),3):
					var a:=atlas.get_pixelv(Vector2i(src.position)+Vector2i(x,y))
					var b:=photo.get_pixelv(Vector2i(slot.position)+Vector2i(x,y))
					error=maxf(error,maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b))))
			check(error<.009,"native pixels "+item[3]+" "+str(error))
		if Capture.enabled(): check(Capture.save(root,"card_sheet",ui.Era.LABELS[e]),"catalogue image")
	if graphics and Capture.enabled():
		ui.overview=true
		ui.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		check(Capture.save(root,"card_sheet","all_units"),"all price cards")
	ui.queue_free()
	await process_frame
	print("CATALOGUE checks ",checks," failures ",errors)
	quit(int(errors>0))
