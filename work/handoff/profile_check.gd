extends SceneTree
const Main = preload("res://view/main.gd")
func _initialize():
	var expected := OS.get_cmdline_user_args()[0]
	print("profile ", Main.profile_dir, " app ", OS.get_user_data_dir())
	quit(0 if Main.profile_dir.get_file()==expected and OS.get_user_data_dir().get_file()=="SMOG" else 1)
