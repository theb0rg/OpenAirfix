extends Node
# BorgNet test: the same flight test as the original's recorder (afrec.exe, ops/airfix notes). OA_FLIGHTTEST="T0;x,y,z;speed":
# at mission time T0 the player's plane is moved to (x, y, z) (game coordinates), keeps its orientation, flies at
# `speed` along its nose with the engine running; controls from OA_GCTL (mission time). Log: OA_AIR_LOG=PLAYER.
var done := false
var plane: OaAircraft = null
var t_end := 0.0
func _physics_process(_d: float) -> void:
	var g = get_parent()
	if plane and is_instance_valid(plane) and float(g.time) < t_end and plane.get_last_contacts().size() > 0:
		print("CONTACT %.3f %s" % [float(g.time), str(plane.global_position)])
	if done or not OS.has_environment("OA_FLIGHTTEST"):
		return
	var a := OS.get_environment("OA_FLIGHTTEST").split(";")
	if float(g.time) < float(a[0]) or not g.actors.has(g.player_uid):
		return
	done = true
	var n: OaAircraft = g.actors[g.player_uid]["node"]
	var c := a[1].split_floats(",")
	var b := n.global_transform.basis
	n.global_transform = Transform3D(b, Vector3(c[0], c[1], -c[2]))
	n.set_velocity(b.z.normalized() * float(a[2]))
	n.set_ang_momentum(Vector3.ZERO)
	n.debug_set_engine(1.0, 1.0, false, true)
	n.debug_set_ground(false, 0)
	n.reset_physics_interpolation()
	g.actors[g.player_uid]["prev_pos"] = n.global_position
	plane = n
	t_end = float(g.time) + 6.0
	print("FLIGHTTEST at %.3f: %s" % [float(g.time), str(n.global_position)])
