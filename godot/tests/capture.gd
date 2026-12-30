extends RefCounted
# Never overwrite screenshots cited by earlier experiment reports.
# Both capture switches now use one layout, even outside verify.ps1.
static func enabled() -> bool:
	var args:=OS.get_cmdline_user_args()
	return DisplayServer.get_name()!="headless" and ("--capture" in args or "--save" in args)

static func save(root:Window,suite:String,tag:String) -> bool:
	var world:="2d" if "--world2d" in OS.get_cmdline_user_args() else "3d"
	var dir:=ProjectSettings.globalize_path("res://../work/ingame/local/screens/").path_join(world).path_join(suite)
	if DirAccess.make_dir_recursive_absolute(dir)!=OK: return false
	var frame:=root.get_texture().get_image()
	return frame!=null and not frame.is_empty() and frame.save_png(dir.path_join(tag+".png"))==OK
