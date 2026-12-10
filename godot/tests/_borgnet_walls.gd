extends Node
# BorgNet test: walls around a point (OA_WALLS="x,y,z", game coordinates): for headings every 15°, the first hit of the
# planes' collision world within 12 units — distance, normal (game coordinates) and surface.
var done := false
func _physics_process(_d: float) -> void:
	var g = get_parent()
	if done or float(g.time) < 1.5:
		return
	done = true
	var c := OS.get_environment("OA_WALLS").split_floats(",")
	var p := Vector3(c[0], c[1], -c[2])
	var ri: int = g.point_room(p)
	for k in 24:
		var a := deg_to_rad(15.0 * k)   # heading in game terms: atan2(x, z)
		var d := Vector3(sin(a), 0, -cos(a)) * 12.0
		var h: Dictionary = OaAircraft.trace_world(p, p + d, ri, true, true)
		if h["hit"]:
			var n: Vector3 = h.get("normal", Vector3())
			print("WALL heading %5.1f dist %5.2f normal (%.2f, %.2f, %.2f) surface %s" % [15.0 * k, 12.0 * float(h["t"]), n.x, n.y, -n.z, str(h.get("surface", "?"))])
		else:
			print("WALL heading %5.1f none within 12" % [15.0 * k])
