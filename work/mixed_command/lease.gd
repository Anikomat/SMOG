extends RefCounted
## Only the offline collection launchers supply a heartbeat. Check it from
## the existing simulation loop, with no extra game, thread or timer node.
var path:=""
var next_check:=0
var stamp:=-1
var changed:=0
var stopped:=false

func _init():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--heartbeat="):
			path=arg.trim_prefix("--heartbeat=")

func active() -> bool:
	if path.is_empty(): return true
	if stopped: return false
	var now:=Time.get_ticks_msec()
	if now<next_check: return true
	while true:
		now=Time.get_ticks_msec()
		var modified:=FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else 0
		if modified!=stamp:
			stamp=modified
			changed=now
		if modified<=0 or now-changed>=30000:
			stopped=true
			printerr("Collection cancelled because the launcher is no longer responding")
			return false
		if not FileAccess.file_exists(path+".paused"):
			next_check=now+1000
			return true
		OS.delay_msec(500)
	return false
