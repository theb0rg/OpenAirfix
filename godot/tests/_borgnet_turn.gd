# BorgNet: what a held turn key does at cruise — straight 3 s, aileron A for 3 s (or OA_TURN_ELEV: elevator 3-4 s),
# straight after, full throttle,
# empty world. Prints every 0.25 s: time, height, climb rate, bank, nose, heading. OA_TURN_AIL=-1 (key), OA_TURN_V=3.
#   godot --headless --path godot -s res://tests/_borgnet_turn.gd
extends SceneTree
func _init() -> void:
	var root := Node3D.new()
	get_root().add_child.call_deferred(root)
	await process_frame
	var ail := float(OS.get_environment("OA_TURN_AIL")) if OS.has_environment("OA_TURN_AIL") else -1.0
	var v0 := float(OS.get_environment("OA_TURN_V")) if OS.has_environment("OA_TURN_V") else 3.0
	var ac := OaAircraft.new()
	ac.speed_pct = 100
	ac.control_pct = 100
	ac.mass = 100
	ac.collisions = false
	ac.simulate = false
	ac.tick_rate = 1000.0 / 12.0
	root.add_child(ac)
	ac.global_transform = Transform3D(Basis(), Vector3(0, 100, 0))
	ac.set_velocity(ac.global_transform.basis.z * v0)
	ac.throttle = 1.0
	ac.start_engine()
	var last_y := 100.0
	var h0 := 0.0
	for i in 37:
		var t := i * 0.25
		ac.aileron = ail if t >= 3.0 and t < 6.0 else 0.0
		if OS.has_environment("OA_TURN_ELEV"):   # pull/push instead: elevator from 3 s to 4 s (port sign: + = nose up)
			ac.aileron = 0.0
			ac.elevator = float(OS.get_environment("OA_TURN_ELEV")) if t >= 3.0 and t < 4.0 else 0.0
		if i > 0:
			for k in 15:
				if OS.has_environment("OA_TURN_LEVEL"):   # cancel the nose-up of a bank (|bank|·0.014 against 0.008 per elevator unit)
					var rb := ac.global_transform.basis.orthonormalized()
					ac.elevator = -absf(rb.x.y) * 0.014 / 0.008 * float(OS.get_environment("OA_TURN_LEVEL"))
				if OS.has_environment("OA_TURN_HOLD"):   # the game's assist (mission_game.level_turn_elevator)
					ac.elevator = preload("res://scripts/level_turn.gd").elevator(ac, 0.0, 1.0 / 60.0)
				ac.step(1.0 / 60.0)
		var b := ac.global_transform.basis.orthonormalized()
		var nose := b.z
		var right := -b.x   # port: +X is the left wing
		var y := ac.global_position.y
		var head := rad_to_deg(atan2(nose.x, nose.z))
		if i == 0: h0 = head
		print("TURN t=%4.2f y=%7.3f climb=%+6.2f/s bank=%+6.1f nose=%+6.1f heading=%+7.1f v=%.2f ail=%+.2f" % [t, y - 100.0,
			(y - last_y) / 0.25 if i > 0 else 0.0, rad_to_deg(asin(clampf(-right.y, -1, 1))), rad_to_deg(asin(clampf(nose.y, -1, 1))),
			head - h0, ac.get_velocity().length(), ac.aileron])
		last_y = y
	quit()
