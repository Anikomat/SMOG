extends RefCounted

var file:String
# The main window survives a battlefield change. Keep its normal bounds
# for the reverse transition, including a second monitor's desktop origin.
static var initialized:=false
static var normal:=Rect2i()
static var maximized:=false

func full(window:Window) -> bool:
	return window.mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN]

func restore(ui):
	file=ui.profile_dir.path_join("display.cfg")
	if initialized or ui.get_tree().current_scene!=ui or DisplayServer.get_name()=="headless": return
	initialized=true
	var settings:=ConfigFile.new()
	if settings.load(file)==OK and settings.get_value("display","fullscreen",false)==true:
		select(ui.get_window(),true,false)

func select(window:Window,fullscreen:bool,remember:=true):
	if full(window)==fullscreen or DisplayServer.get_name()=="headless": return
	if fullscreen:
		maximized=window.mode==Window.MODE_MAXIMIZED
		if not maximized: normal=Rect2i(window.position,window.size)
		window.mode=Window.MODE_FULLSCREEN
	else:
		window.mode=Window.MODE_WINDOWED
		if maximized:
			window.mode=Window.MODE_MAXIMIZED
		elif normal.has_area():
			var screen:=DisplayServer.get_screen_from_rect(normal)
			if screen<0: screen=window.current_screen
			var desktop:=DisplayServer.screen_get_usable_rect(screen)
			var size:=normal.size.min(desktop.size)
			window.size=size
			window.position=normal.position.clamp(desktop.position,desktop.end-size)
	if remember:
		var settings:=ConfigFile.new()
		settings.set_value("display","fullscreen",full(window))
		if DirAccess.make_dir_recursive_absolute(file.get_base_dir())!=OK or settings.save(file)!=OK:
			push_warning("无法保存窗口设置")
