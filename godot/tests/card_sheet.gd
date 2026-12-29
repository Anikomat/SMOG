extends SceneTree

# Native-scale, labelled proof using the actual card renderer and bitmap type.
class Catalogue extends "res://view/main.gd":
	const DISPLAY:=[0,6,7,1,9,8,10,2,11,3,12,13,14,4,15,16,5,17]
	const BOUNDS:=Rect2i(180,222,1080,456)
	func _draw():
		var p:=Vector2(BOUNDS.position)
		box(Rect2(BOUNDS),Color("030d15"),Color("315364"))
		label(p.x+21,p.y+37,"SMOG",GOLD,24)
		label(p.x+135,p.y+34,"单位图鉴",LIGHT)
		label(p.x+977,p.y+34,"18  /  18",CYAN)
		pixel_block(Rect2(p+Vector2(19,53),Vector2(1042,1)),Color("285368"))
		for i in DISPLAY.size():
			var id:int=DISPLAY[i]
			var model:Dictionary=session.data.units[id]
			var at:=p+Vector2(20+174*(i%6)+4*(i%6/3),69+125*(i/6))
			skin.bevel(self,Rect2(at,Vector2(166,114)))
			skin.portrait(self,Rect2(at+Vector2(11,4),Vector2(144,82)),id,CARDS)
			pixel_block(Rect2(at+Vector2(7,88),Vector2(152,1)),Color("285368"))
			label(at.x+10,at.y+105,model.name,LIGHT)
			label(at.x+156-model.role.length()*12,at.y+105,model.role,GOLD)

func _init():
	call_deferred("run")

func run():
	var ui:=Catalogue.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	ui.field.visible=false
	await process_frame
	await RenderingServer.frame_post_draw
	var photo:=root.get_texture().get_image().get_region(Catalogue.BOUNDS)
	var output:=ProjectSettings.globalize_path("res://../work/miniatures/cards.png")
	quit(int(photo.save_png(output)!=OK))
