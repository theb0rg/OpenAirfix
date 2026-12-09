extends SceneTree
# BorgNet: poziomy z archiwum i z dysku (User\Save\Levels luzem)
func _init() -> void:
	var m := OaMission.new()
	m.set_game_dir(OS.get_cmdline_user_args()[0], "English")
	var l := m.list_game_files("User\\Save\\Levels", ".level")
	l.sort()
	print("LEVELS ", l.size(), " ", ", ".join(l))
	m.free()
	quit()
