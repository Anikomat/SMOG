extends SceneTree
const Battle=preload("res://sim/battle.gd")
func _init():
	var b:=Battle.new(44115)
	var args:=OS.get_cmdline_user_args()
	# verify.ps1 runs the active policy. Training passes its candidate path.
	if args.is_empty(): args.append("res://assets/validated_ai.json")
	if args.size()!=1 or not b.install_bundle(JSON.parse_string(FileAccess.get_file_as_string(args[0]))):
		quit(1)
		return
	b.pilot=[true,true]
	for t in 125: b.step()
	if b.deployment[0].purchases.min()<2 or b.tactics.commanders[0].calls.min()<1 or b.tactics.calls[0]==0 or b.money.min()<0:
		quit(1)
		return
	var checks=preload("res://tests/order_assertions.gd").new()
	if not checks.run(JSON.parse_string(FileAccess.get_file_as_string(args[0]))):
		quit(1)
		return
	print("BUNDLE PASS")
	quit()
