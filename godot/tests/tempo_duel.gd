extends "res://tests/economy_arena.gd"
# Per-side model injection, including the two networks normally shared by
# both teams. The production battle loop and accounting stay unchanged.
class PairedPosture extends "res://sim/doctrine.gd":
	var models:=[]
	func plan(brain,b,g,u,contact:bool,focus:Vector2):
		models[g.team].plan(brain,b,g,u,contact,focus)

class PairedRotation extends "res://sim/neural_policy.gd":
	var models:=[]
	func decide(b,g,candidates:Array,n:int,away:int,deficit:float,limit:int):
		models[g.team].decide(b,g,candidates,n,away,deficit,limit)

func configure_policies(b:Battle,job:Dictionary) -> bool:
	if job.get("live",false): return true
	var posture:=PairedPosture.new()
	var rotation:=PairedRotation.new()
	for team in 2:
		var folder:String=job.teams[team]+"/"
		var cfg=JSON.parse_string(FileAccess.get_file_as_string(folder+"validated_ai.json"))
		var policy=JSON.parse_string(FileAccess.get_file_as_string(folder+"air_policy.json"))
		if not Battle.Airspace.Director.valid(policy) or not Economy.valid(policy.economy): return false
		b.air.director.policy[team]=PackedFloat32Array(policy.weights)
		b.economy.policy[team]=PackedFloat32Array(policy.economy.weights)
		if not team:
			if not b.install_bundle(cfg): return false
		else:
			var other:=Battle.Tactics.new()
			var cmd:=Battle.Tactics.Commander.new()
			var deploy:=Battle.Deployment.new()
			if not other.load_config(cfg.tactics) or not cmd.load_layers(cfg.mission): return false
			if not deploy.dispatch.load_layers(cfg.dispatch) or not deploy.mix.load_layers(cfg.mix): return false
			b.tactics.opponent_squad=other.networks[0]
			b.tactics.opponent_side=team
			b.tactics.commanders[team]=cmd
			b.deployment[team]=deploy
		var pose:=Battle.Tactics.Doctrine.new()
		var rot:=Battle.Rotation.Neural.new()
		if not pose.load_model(folder+"doctrine.json") or not rot.load_model(folder+"rotation_net.json"): return false
		posture.models.append(pose)
		rotation.models.append(rot)
	b.tactics.doctrine=posture
	b.rotation.net=rotation
	return true