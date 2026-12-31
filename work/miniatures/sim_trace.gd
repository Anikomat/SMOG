extends SceneTree

const Battle=preload("res://sim/battle.gd")

func _init():
	var args:=OS.get_cmdline_user_args()
	var custom:={}
	if args[0]!="valley":
		custom=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var b:=Battle.new(int(args[1]),custom)
	b.pilot=[true,true]
	var trace:=HashingContext.new()
	trace.start(HashingContext.HASH_SHA256)
	var shots:=0
	for i in int(args[2]):
		b.step()
		var state:=[b.time,b.money,b.owner,b.presence,b.occupation,b.scores,b.heat,b.rng.state,b.winner,b.front.zones]
		for g in b.groups:
			state.append([g.id,g.joined_ratio(),g.mode,g.queue,g.line,g.center,g.casualties,g.retreat,g.spent,g.cut,g.roster])
		for u in b.living:
			state.append([u.id,u.model.id,u.group,u.hp,u.pos,u.people.pos,u.people.health,u.people.active,u.ammo,u.at_rounds,u.state,u.isolated,u.face])
		for q in b.weapons.shots:
			state.append(q.slice(0,8))
			shots+=1
		trace.update(var_to_bytes(state))
		if b.winner>=0: break
	print("TRACE ",JSON.stringify({"seed":int(args[1]),"ticks":b.time,"scores":b.scores,"shots":shots,"living":b.living.size(),"state":trace.finish().hex_encode()}))
	quit()
