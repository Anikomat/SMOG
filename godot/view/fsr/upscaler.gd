extends Node2D

# Reconstruct the painted terrain in 2D, or the complete depth-tested scene
# in 3D. Orders and the interface retain native resolution.
const EASU=preload("res://view/fsr/easu.gdshader")
const RCAS=preload("res://view/fsr/rcas.gdshader")
const SGSR=preload("res://view/sgsr/sgsr1.gdshader")
const NIS=preload("res://view/nis/nis.gdshader")
const PhaseTable=preload("res://view/nis/coefficients.gd")
const Layout=preload("res://view/hud_layout.gd")
const LOGICAL:=Layout.FIELD
const WINDOW:=Layout.WINDOW
const NAMES:=["原生","FSR 1 质量","FSR 1 性能","SGSR 1 质量","SGSR 1 性能","NIS 质量","NIS 性能"]
const SCALE:=[1.,1.5,2.,1.5,2.,1.5,2.]
var world:=Node2D.new()
var mode:=0
var input_view:SubViewport
var restored:SubViewport
var reconstruction:TextureRect
var output:TextureRect
var pixels:=Vector2i.ZERO
var internal:=Vector2i.ZERO
var paired:=false
var refresh:=true

func _ready():
	add_child(world)
	get_viewport().size_changed.connect(resize)
	resize()

func stage() -> SubViewport:
	var node:=SubViewport.new()
	node.world_2d=World2D.new()
	node.disable_3d=true
	node.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	node.render_target_clear_mode=SubViewport.CLEAR_MODE_ALWAYS
	node.gui_disable_input=true
	return node

func filter(source:SubViewport,program:Shader) -> TextureRect:
	var rect:=TextureRect.new()
	rect.texture=source.get_texture()
	if program:
		rect.material=ShaderMaterial.new()
		rect.material.shader=program
		if program==NIS: rect.material.set_shader_parameter("coefficients",PhaseTable.create())
	rect.mouse_filter=Control.MOUSE_FILTER_IGNORE
	rect.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	rect.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR if program==SGSR or program==NIS else CanvasItem.TEXTURE_FILTER_NEAREST
	return rect

func set_mode(next:int):
	next=clampi(next,0,SCALE.size()-1)
	if mode==next: return
	var old:=mode
	mode=next
	if old!=0 and mode!=0 and (old-1)/2==(mode-1)/2:
		resize()
	else:
		configure()

func set_paired(enabled:bool):
	if paired==enabled: return
	paired=enabled
	if mode==0: configure()
	else: resize()

func configure():
	if input_view:
		world.reparent(self,false)
		remove_child(output)
		output.queue_free()
		var first:=restored if restored else input_view
		remove_child(first)
		first.queue_free()
		input_view=null
		restored=null
		output=null
		reconstruction=null
	if mode!=0 or paired:
		input_view=stage()
		if mode in [1,2]:
			restored=stage()
			add_child(restored)
			restored.add_child(input_view)
			reconstruction=filter(input_view,EASU)
			restored.add_child(reconstruction)
			output=filter(restored,RCAS)
		else:
			add_child(input_view)
			output=filter(input_view,NIS if mode>=5 else (SGSR if mode>0 else null))
		world.reparent(input_view,false)
		add_child(output)
		output.size=LOGICAL
	resize()

func present(intermediate:bool,moved:bool):
	if not paired or not input_view: return
	# A stationary camera can reuse the lit background on an intermediate
	# frame. Panning, resizes and newly decoded terrain force a fresh bake.
	if intermediate and not moved and not refresh: return
	input_view.render_target_update_mode=SubViewport.UPDATE_ONCE
	if restored: restored.render_target_update_mode=SubViewport.UPDATE_ONCE
	refresh=false

func resize():
	if not is_inside_tree(): return
	# WindowTexture.get_size() reports the stretch twice on GL.
	var physical:=Vector2(get_window().size)
	var factor:=minf(physical.x/WINDOW.x,physical.y/WINDOW.y)
	pixels=Vector2i((LOGICAL*factor).round()).maxi(16)
	internal=Vector2i((Vector2(pixels)/float(SCALE[mode])).round()).maxi(8)
	if not input_view: return
	input_view.size=internal
	input_view.canvas_transform=Transform2D.IDENTITY.scaled(Vector2(internal)/LOGICAL)
	var updates:=SubViewport.UPDATE_ONCE if paired else SubViewport.UPDATE_ALWAYS
	input_view.render_target_update_mode=updates
	if restored:
		restored.size=pixels
		restored.render_target_update_mode=updates
		reconstruction.size=Vector2(pixels)
	refresh=true

func refresh_tiles():
	if paired: present(false,true)
