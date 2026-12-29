extends RefCounted

# Layered interpolation for the orthographic battlefield. No whole-screen
# cross-fade, no readback and no prediction past a confirmed simulation pose.
# Each visible sprite has two simulation positions. A generated frame moves
# the same sprite or model on the GPU, using the height map and current camera.
const Rhythm=preload("res://view/rhythm.gd")
const WIDTH:=256
var enabled:=false
var intermediate:=false
var base_alpha:=-2.
var current_alpha:=0.
var key_origin:=Vector2.ZERO
var key_zoom:=-1.
var snapshot:Dictionary={}
var motion:=PackedVector4Array()
var sources:={}
var texture:ImageTexture
var heights:ImageTexture
var prepared:=0
var filled:=0
var rows:=0
var yaw_base:=0
var active_frame:=-1
var ui_shift:=Vector2.ZERO

func configure(view,active:bool):
	if active==enabled: return
	enabled=active
	intermediate=false
	snapshot={}
	key_zoom=-1.
	prepared=0
	filled=0
	active_frame=-1
	var material:ShaderMaterial=view.batch.material
	material.set_shader_parameter("between",false)
	if enabled:
		if view.floor_map.surface:
			heights=view.volume.terrain.walk_texture if view.volume and view.volume.terrain.walk_texture else ImageTexture.create_from_image(view.floor_map.surface)
			material.set_shader_parameter("elevation_map",heights)
	else:
		material.set_shader_parameter("endpoints",null)
		material.set_shader_parameter("elevation_map",null)
		texture=null
		heights=null
		motion.clear()
		sources.clear()
		rows=0
		yaw_base=0
	view.scaler.set_paired(active and not view.volume)

func begin(view,f:Dictionary,alpha:float) -> bool:
	if not enabled: return false
	var origin:Vector2=view.ground.position
	var zoom:float=view.scale_factor
	var first:float=base_alpha+1. if base_alpha<0 else base_alpha
	var second:float=alpha+1. if alpha<0 else alpha
	var shift:=origin-key_origin
	var step:=alpha-base_alpha
	var material:ShaderMaterial=view.batch.material
	var draw:=Engine.get_frames_drawn()
	var fresh:=active_frame!=draw
	# Do not synthesize across an order, casualty, camera cut, reverse
	# scrub, simulation interval boundary or asset/scale change.
	var can_fill:bool=fresh and not intermediate and is_same(f,snapshot) and key_zoom==zoom and (view.volume!=null or not view.scaler.refresh)
	can_fill=can_fill and heights!=null and texture!=null and view.visible_count>0 and shift.length_squared()<196.
	can_fill=can_fill and step>.00001 and step<=.5 and (base_alpha<0)==(alpha<0) and second>=0. and second<=1.
	active_frame=draw
	view.scaler.present(can_fill,shift!=Vector2.ZERO or view.levels.is_processing())
	if can_fill:
		current_alpha=second
		ui_shift=shift
		material.set_shader_parameter("between",true)
		material.set_shader_parameter("phase_pair",Vector2(first,second))
		material.set_shader_parameter("pan_delta",shift)
		intermediate=true
		filled+=1
		return true
	if fresh: prepared+=1
	if intermediate: material.set_shader_parameter("between",false)
	intermediate=false
	key_origin=origin
	key_zoom=zoom
	base_alpha=alpha
	snapshot=f
	sources.clear()
	var need:=maxi(1,(f.pos.size()+WIDTH-1)/WIDTH)
	if need>rows:
		rows=nearest_po2(need)
		# Second plane stores yaw deltas and the first-step animation clock.
		yaw_base=WIDTH*rows
		motion.resize(WIDTH*rows+yaw_base)
		texture=null
	return false

func commit(view):
	if not enabled or not heights or view.visible_count==0: return
	var image:=Image.create_from_data(WIDTH,motion.size()/WIDTH,false,Image.FORMAT_RGBAF,motion.to_byte_array())
	if texture==null:
		texture=ImageTexture.create_from_image(image)
		view.batch.material.set_shader_parameter("endpoints",texture)
	else: texture.update(image)

# CPU hit testing and fresh muzzle flashes follow the same confirmed segment.
func phase(j:int,t:float) -> float:
	var tick:int=snapshot.tick-int(base_alpha<0.)
	if snapshot.get("starts",{}).get(j,-100)!=tick: return t
	var key:int=snapshot.squads[j]*8+snapshot.members[j]+1
	return Rhythm.phase(t,Rhythm.delay(key,tick))

func position(j:int,t:float) -> Vector2:
	t=phase(j,t)
	if base_alpha<0:
		var h:Vector3=snapshot.history[j]
		return Vector2(h.x,h.y).lerp(snapshot.prev[j],t)
	var start:Vector2=snapshot.prev[j]
	return start.lerp(snapshot.pos[j],t)

func hover(view,index:int) -> Vector2:
	var pt:Vector2=view.hover_points[index]
	if not intermediate: return pt
	var j:int=view.hover_ids[index]
	var first:=base_alpha+1. if base_alpha<0. else base_alpha
	var offset:Vector2=view.project(position(j,current_alpha))-view.project(position(j,first))
	if snapshot.special.has(j) and (snapshot.equipment[j]/8)%21==18:
		var h:Vector3=snapshot.special[j]
		var low:=h.x if base_alpha<0. else h.y
		var high:=h.y if base_alpha<0. else h.z
		pt.y+=view.AirDisplay.height(lerpf(low,high,first),key_zoom,false)-view.AirDisplay.height(lerpf(low,high,current_alpha),key_zoom,false)
	return pt+ui_shift+offset*key_zoom
