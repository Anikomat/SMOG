extends SceneTree
## Collapse can eject a garrison between two shooters in the same tick.
## Exercise both coordinate-only changes and moves across targeting cells.
const Profile=preload("res://tests/sim_profile.gd")
const Battle=Profile.Battle
const Maps=Profile.Maps
var checks:=0
var errors:=0

func check(ok:bool,why:String):
	checks+=1
	if ok: return
	errors+=1
	printerr("FAIL ",why)

func run(b:Battle):
	var gun:=b.weapons
	var props:=b.environment.props
	Profile.deploy(b,120)
	b.time=8
	var foot:Array[Battle.Squad]=[]
	for u in b.living:
		if u.team and u.people.foot: foot.append(u)
	var from:=PackedVector2Array()
	var houses:=PackedInt32Array()
	var next:=0
	# Search the real map, preserving its street angles and usable doors.
	for i in props.pos.size():
		if not b.quarters.suitable(b,i): continue
		var u:=foot[next]
		var gate:=b.quarters.door(b,u,i)
		if not gate.is_finite(): continue
		var center:Vector2=b.map.structures.boxes[i].get_center()
		var cross_cell:=Vector2i(center/gun.CELL)!=Vector2i(b.map.safe_point(gate,false)/gun.CELL)
		if cross_cell!=(next!=0): continue
		u.house_goal=i
		u.house_gate=gate
		b.quarters.claims[i]=weakref(u)
		b.quarters.enter(b,u)
		houses.append(i)
		from.append(u.pos)
		next+=1
		if next==4: break
	check(next==4,"test garrisons available")
	if next<4: return
	var reserved:=foot[4]
	foot[1].seen=b.time+1
	foot[2].seen=-1
	foot[3].seen=-1
	b.traffic.rebuild(b)
	gun.prepare(b)
	# Shells land before this step's sight scan builds the contact list.
	var first:=foot[3]
	var former:=Vector2i(from[3]/gun.CELL)
	b.environment.damage(houses[3],props.full[houses[3]]*2.,false)
	b.quarters.flush(b)
	var gate_cell:=Vector2i(first.pos/gun.CELL)
	check(first.hp>0. and first.seen<b.time and former!=gate_cell,"shell dislodges an unseen garrison")
	check(not gun.pending[first.team][former.x+former.y*gun.side].has(first),"old observation cell cleared")
	check(gun.pending[first.team][gate_cell.x+gate_cell.y*gun.side].has(first),"eligible in new cell")
	gun.observe(b,0,first.pos,50.,.01)
	check(first.seen==b.time+3,"scout sees survivors at their actual position")
	for u in b.living:
		if u.seen>=b.time: gun.add_contact(u)
	if gun.native: gun.table.prepare(b,gun)
	check(gun.table.active==gun.native,"expected targeting backend")
	gun.selection.pending[reserved.id]=13.
	if gun.native: gun.table.committed(reserved,13.)
	for i in 3:
		var u:=foot[i]
		var house:=houses[i]
		var old:=Vector2i(from[i]/gun.CELL)
		b.environment.damage(house,props.full[house]*2.,false)
		b.quarters.flush(b)
		var cell:=Vector2i(u.pos/gun.CELL)
		var present:=i!=2
		check(u.garrison<0 and u.hp>0. and u.pos!=from[i],"survived collapse")
		check((cell!=old)==(i!=0),"cell boundary")
		var key:=cell.x+cell.y*gun.side
		var original:=old.x+old.y*gun.side
		check(gun.bins[u.team][key].has(u)==present,"visibility preserved")
		if old!=cell:
			check(not gun.bins[u.team][original].has(u),"old cell cleared")
			check(not gun.pending[u.team][original].has(u),"old observation bucket cleared")
			check(gun.pending[u.team][key].count(u)==1,"scout can still find the squad")
			check(gun.occupied[u.team].has(original)==(not gun.bins[u.team][original].is_empty()),"occupied cells")
		if gun.native:
			var table:=gun.table
			check(table.offsets.has(u.id)==present,"no hidden roster entry")
			if present:
				var off:int=table.offsets[u.id]
				var records:PackedFloat64Array=table.records[u.team]
				check(Vector2(records[off],records[off+1])==u.pos,"revised centre")
				check(records[off+6]==u.hp,"revised health")
			var keep:int=table.offsets[reserved.id]
			check(table.records[reserved.team][keep+8]==13.,"earlier fire commitment")
	if gun.table.active: gun.table.finish()
	gun.prepare(b)
	check(gun.bins[1].all(func(cell:Array): return cell.is_empty()),"next tick clears moved contact")
	for u in [foot[1],foot[2]]:
		var cell:=Vector2i(u.pos/gun.CELL)
		check(gun.pending[u.team][cell.x+cell.y*gun.side].count(u)==1,"no duplicate on next scan")

func _init():
	var b:=Profile.Session.new(Maps.load_map(Maps.folder("moscow"),true,false))._battle
	run(b)
	print("EVACUATION native ",b.weapons.native," checks ",checks," failures ",errors)
	quit(int(errors>0))
