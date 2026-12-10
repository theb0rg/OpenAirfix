extends Node
# BorgNet test: the same flight test as the original's recorder (afrec.exe, ops/airfix notes).
# OA_FLIGHTTEST="T0;x,y,z;speed[;nx,nz | ;nx,ny,nz,ux,uy,uz]": at mission time T0 the player's plane is moved to (x, y, z)
# (game coordinates), level, nose along (nx, 0, nz) (default: its own heading) or with the nose and up axes given, and
# flies at `speed` along its nose with the engine running for 8 s; controls from OA_GCTL (mission time).
# Log: OA_AIR_LOG=PLAYER. OA_FLIGHTTEST_TAKEOFF=1: the start of the recorder's takeoff (on the runway: ground flag set,
# probe counter 50, so the probes run at once).
# The plane is placed once it is asleep on the runway (the rest counter, AfVehicle 0x1001ba9a: no physics, the forces
# zeroed), as the recorder places the original's parked plane: a step integrates the forces of the step before
# (EulerODE first), so the first step after placing integrates none in both. Start the controls in OA_GCTL a moment
# after T0 (e.g. "T0+0.001,1,0,0"): a control wakes the plane, so at T0 they must still be 0. "FLIGHTTEST start T" is
# the time of placing. At the start the collision gate +0x414 and the probe counter +0x5e4 are 0, as the recorder
# writes them in the original: a wall hit then meets the same gate phase in both.
# OA_FLIGHTTEST_STATE=1 prints the state every step (STATE lines: position, momentum, angular momentum, game coordinates).
var placed := 0
var plane: OaAircraft = null
var t_start := 0.0
var t_end := 0.0
var basis := Basis()
var pos := Vector3()
var speed := 0.0
func _physics_process(_d: float) -> void:
	var g = get_parent()
	if plane and is_instance_valid(plane) and placed == 1 and float(g.time) < t_end:
		if plane.get_last_contacts().size() > 0:
			print("CONTACT %.3f %s" % [float(g.time) - t_start, str(plane.global_position)])
		if OS.has_environment("OA_FLIGHTTEST_STATE"):
			var p := plane.global_position
			var m := plane.get_momentum()
			var l := plane.get_ang_momentum()
			print("STATE %.4f pos=(%.3f,%.3f,%.3f) P=(%.1f,%.1f,%.1f) L=(%.4f,%.4f,%.4f) thrustk=%.3f ground=%d contacts=%d gate=%d" % [
				float(g.time) - t_start, p.x, p.y, -p.z, m.x, m.y, -m.z, -l.x, -l.y, l.z, plane.get_thrust_k(),
				int(plane.is_on_ground()), plane.get_last_contacts().size(), int(plane.detect_counter)])
	if placed >= 1 or not OS.has_environment("OA_FLIGHTTEST"):
		return
	var a := OS.get_environment("OA_FLIGHTTEST").split(";")
	if float(g.time) < float(a[0]) or not g.actors.has(g.player_uid):
		return
	plane = g.actors[g.player_uid]["node"]
	if not plane.is_resting():
		print("FLIGHTTEST the plane is not asleep at T0: its runway forces act on the first step")
	var c := a[1].split_floats(",")
	pos = Vector3(c[0], c[1], -c[2])
	speed = float(a[2])
	var nose := plane.global_transform.basis.z
	var up := Vector3.UP
	if a.size() > 3:
		var h := a[3].split_floats(",")
		nose = Vector3(h[0], 0, -h[1])
		if h.size() >= 6:
			nose = Vector3(h[0], h[1], -h[2])
			up = Vector3(h[3], h[4], -h[5]).normalized()
	if up == Vector3.UP:
		nose = Vector3(nose.x, 0, nose.z)   # level
	nose = nose.normalized()
	up = (up - nose * up.dot(nose)).normalized()
	basis = Basis(up.cross(nose), up, nose)   # +X of the port's body = the left wing (Etap 156)
	_place(g)
	placed = 1
	t_start = float(g.time)
	t_end = t_start + 8.0
	print("FLIGHTTEST start %.4f at %s nose %s" % [t_start, str(plane.global_position), str(basis.z)])
func _place(g) -> void:
	plane.global_transform = Transform3D(basis, pos)
	plane.set_velocity(basis.z * speed)
	plane.set_ang_momentum(Vector3(0, 1e-9, 0))   # a non-zero value clears the rest counter (+0x458), as the recorder does
	plane.set_ang_momentum(Vector3.ZERO)
	plane.debug_set_engine(1.0, 1.0, false, true)
	if OS.has_environment("OA_FLIGHTTEST_TAKEOFF"):
		plane.debug_set_ground(true, 50)
	else:
		plane.debug_set_ground(false, 0)
	plane.detect_counter = 0
	plane.reset_physics_interpolation()
	g.actors[g.player_uid]["prev_pos"] = pos
