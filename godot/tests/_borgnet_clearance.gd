extends Node
# BorgNet test: where in this level is there room for a flight test? At 1.5 s, every 1 unit in every room's box,
# trace 16 horizontal directions (8 units) and up / down (2 units) against the world the planes collide with;
# print the 12 points with the most free room around them (game coordinates, z mirrored), with the room name.
var done := false
func _physics_process(_d: float) -> void:
	var g = get_parent()
	if done or float(g.time) < 1.5:
		return
	done = true
	var best := []
	for ri in g.room_geo.size():
		var tris = g.room_geo[ri].get("tris", PackedVector3Array())
		if tris.size() < 3:
			continue
		var box := AABB(tris[0], Vector3.ZERO)
		for v in tris:
			box = box.expand(v)
		var y := box.position.y + 1.5
		while y < box.end.y - 1.5:
			var x := box.position.x + 1.0
			while x < box.end.x - 1.0:
				var z := box.position.z + 1.0
				while z < box.end.z - 1.0:
					var p := Vector3(x, y, z)
					if g.point_room(p) == ri:
						var m := _clear(p, ri)
						if m > 3.0:
							best.append([m, p, OaAircraft.world_room_name(ri)])
					z += 1.0
				x += 1.0
			y += 1.0
	best.sort_custom(func(a, b): return a[0] > b[0])
	var per := {}
	for e in best:
		if not per.has(e[2]):
			per[e[2]] = e
	for k in per:
		var q: Vector3 = per[k][1]
		print("ROOMBEST %.2f room=%s game=(%.2f, %.2f, %.2f)" % [per[k][0], k, q.x, q.y, -q.z])
	var pl = g.actors.get(g.player_uid, {})
	if not pl.is_empty():
		var pp: Vector3 = pl["node"].global_position
		print("PLAYER room=%s game=(%.2f, %.2f, %.2f)" % [OaAircraft.world_room_name(g.point_room(pp)), pp.x, pp.y, -pp.z])
	for i in mini(12, best.size()):
		var p: Vector3 = best[i][1]
		print("CLEAR %.2f room=%s game=(%.2f, %.2f, %.2f)" % [best[i][0], best[i][2], p.x, p.y, -p.z])
	print("CLEAR done, %d points over 3" % best.size())

func _clear(p: Vector3, ri: int) -> float:
	var m := 99.0
	for k in 16:
		var a := TAU * k / 16.0
		var d := Vector3(cos(a), 0, sin(a)) * 8.0
		var h: Dictionary = OaAircraft.trace_world(p, p + d, ri, true, true)
		m = minf(m, 8.0 * float(h["t"]) if h["hit"] else 8.0)
	for d in [Vector3(0, 2, 0), Vector3(0, -2, 0)]:
		var h: Dictionary = OaAircraft.trace_world(p, p + d, ri, true, true)
		if h["hit"] and float(h["t"]) * 2.0 < 1.0:
			return 0.0
	return m
