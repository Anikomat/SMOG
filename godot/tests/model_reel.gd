extends "res://tests/miniatures.gd"

# A controlled animation review, using real motion history, weapon events,
# snapshot interpolation, atlases, shader and effects. The scheduled moves
# and off-screen targets are fixtures here only, never live AI orders.
class View extends Main:
	func _draw():
		if not frame.is_empty(): effects.draw(self,field)

const RATE:=30
const SUBSTEPS:=6
const CROP:=Rect2i(150,150,960,540)
var sim:Main.Session
var actors:=[]
var marks:={}
var jolt_count:=0
var winter_mode:=false
var target

func add_actor(id:int,x:int,y:int,dir:float,velocity:float,stop:int):
	var u=deploy(sim,id,Vector2(x,y),dir)
	if u.people.foot:
		for k in u.people.pos.size():
			# Maintain the test formation in world units while moving.
			u.people.offset[k]=u.people.pos[k]-u.pos
	actors.append([u,dir,velocity,stop])
	marks[id]=u
	return u

func setup_scene():
	if winter_mode: Main.map_folder=Main.winter_folder(0)
	ui=View.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	sim=Main.Session.new(ui.session.data)
	var b:=sim._battle
	b.pilot=[false,false]
	b.time=100
	var f:=ui.field
	f.scale_factor=14.
	f.center=f.project(Vector2(354,381) if winter_mode else Vector2(151,361))
	f.reframe()
	await wait_for_surface()
	if winter_mode:
		add_actor(15,456,292,-PI*.25,0,0)
		add_actor(4,558,446,-PI*.21,3.3,5)
		add_actor(14,267,572,-PI*.217,4.6,7)
		add_actor(5,104,412,-.48,7.15,12)
		add_actor(16,571,631,-.74,6.,23)
		add_actor(7,817,544,-.57,3.35,7)
	else:
		add_actor(11,256,260,-PI*.21,5.14,17)
		add_actor(1,208,384,-PI*.22,6.74,13)
		add_actor(2,196,635,-PI*.233,6.15,21)
		add_actor(0,450,508,-PI*.24,4.98,19)
		add_actor(6,554,382,-PI*.255,3.61,12)
		add_actor(8,-21,475,-PI*.18,7.5,20)
	target=deploy(sim,8,Vector2(1850,359),PI,1)
	target.seen=0
	target.hp=100000.
	ui.frame=sim._snapshot(false)
	ui.refresh()

func release(id:int,seat:=-1,slot:=0):
	var b:=sim._battle
	var u=marks[id]
	if u.model.k==4:
		var p:Vector2=u.pos+Vector2.from_angle(u.heading)*195.
		b.zone=Vector3(p.x,p.y,2.)
		b.weapons.barrage(b,u,u.model.weapons[0])
	else:
		if seat>=0:
			u.people.facing[seat]=u.people.pos[seat].direction_to(target.pos).angle()
			u.people.active[seat]=slot
		b.weapons.shoot(b,u,target,slot,seat,target.pos)
	jolt_count+=1

func tick(step:int) -> Dictionary:
	var b:=sim._battle
	b.time+=1
	b.weapons.shots.clear()
	for entry in actors:
		var u=entry[0]
		u.before=u.prev
		u.prev=u.pos
		u.moving=step<entry[3] and entry[2]>0.
		if u.moving:
			var v:float=entry[2]*minf(1.,(entry[3]-step)*.43)
			u.pos+=Vector2.from_angle(entry[1])*v*b.DT
		if u.people.foot:
			if step>=entry[3]:
				for k in u.people.alive:
					if k%2==0: u.people.guard[k]=b.time+6
			u.people.follow(b,u)
		if not winter_mode and step>8 and u.model.id in [2,11,1,0,6]:
			u.contact=target.pos
			u.contact_until=b.time+5
		u.orient(b.time)
	if winter_mode:
		match step:
			5: release(15)
			11: release(4)
			16: release(14)
			19: release(7,0,0)
	else:
		match step:
			7: release(6,0)
			10: release(0,0)
			12: release(0,3,2)
			14: release(1)
			17: release(11)
			19: release(6,1)
			21: release(0,1)
			23: release(2)
			26: release(0,4,1)
			28: release(0,5)
			30: release(1)
	var snapshot:=sim._snapshot(true)
	ui.frame=snapshot
	ui.effects.queue_shots(snapshot,b.DT)
	return snapshot

func run():
	var args:=OS.get_cmdline_user_args()
	capture="--capture" in args
	winter_mode="--winter" in args
	if DisplayServer.get_name()=="headless":
		printerr("Use a rendering device to record this scene")
		quit(1)
		return
	var base:="snow" if winter_mode else "field"
	var dest:=out+"reel/"+base
	if capture: DirAccess.make_dir_recursive_absolute(dest)
	await setup_scene()
	var samples:={}
	var elevations:={}
	var count:=26 if winter_mode else 35
	for step in count:
		var snapshot:=tick(step)
		for k in SUBSTEPS:
			var index:=step*SUBSTEPS+k
			ui.interp=(k+1.)/SUBSTEPS
			ui.field.present(snapshot,ui.interp)
			ui.effects.advance(1./RATE)
			ui.queue_redraw()
			if ui.field.visible_count>0:
				var cell:=ui.field.mesh.get_instance_custom_data(0)
				samples[int(cell.r)/32]=true
				if winter_mode:
					elevations[int(ui.field.mesh.get_instance_custom_data(2).r)/128]=true
			if not capture and index not in [2,36,60,84,107,109,135,143,165]: continue
			await RenderingServer.frame_post_draw
			var frame:=root.get_texture().get_image().get_region(CROP)
			var file:=(dest+"/%03d.png"%index) if capture else (out+base+"%03d.png"%index)
			check(frame.save_png(file)==OK,"save capture")
	if winter_mode:
		for step in [0,1,2,3,4,5,6]: check(elevations.has(step),"2S1 elevation %d"%step)
	check(jolt_count==sim._battle.weapons.fired,"all scheduled volleys fired")
	check(samples.has(8) and samples.has(4),"both recoil positions")
	print("REEL ",base," frames ",count*SUBSTEPS," gun events ",sim._battle.weapons.fired," phases ",samples.keys()," errors ",errors)
	quit(int(errors>0))
