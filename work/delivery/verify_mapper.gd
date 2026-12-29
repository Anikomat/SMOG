extends SceneTree
func _init():
	var args:=OS.get_cmdline_user_args()
	var tools=load("res://view/main.gd")
	if not tools: quit(2);return
	var tests:=[int(args[1]),int(args[2]),int(args[3]),0,9,1]
	var edge:=OS.get_environment("ProgramFiles(x86)").path_join("Microsoft/Edge/Application/msedge.exe")
	var started:=Time.get_ticks_msec()
	var rc=tools.generate_map(edge,tests,args[0])
	print("MAP: ",rc,"  ms: ",Time.get_ticks_msec()-started)
	quit(rc)
