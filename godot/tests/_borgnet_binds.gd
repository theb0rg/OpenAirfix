extends SceneTree
# BorgNet: wiązania klawiszy z user.ini katalogu gry (WASD)
func _init() -> void:
	Controls.load_all(OS.get_cmdline_user_args()[0])
	for k in ["w", "a", "s", "d", "lshift", "lctrl", "c", "e", "r", "v", "mbutton0", "mbutton1", "up", "space"]:
		print("BIND %-8s %-14s keycode %d" % [k, Controls.binds.get(k, "-"), Controls.keycode(k) if not k.begins_with("mbutton") else 0])
	quit()
