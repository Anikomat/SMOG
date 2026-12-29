extends SceneTree
func _init():
	var test=preload("res://tests/order_assertions.gd").new()
	var valid=test.run()
	print("ORDERS ",test.checks," failures ",test.failures)
	quit(int(not valid))