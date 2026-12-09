extends Node
# (no class_name: loaded by path on servers only, so a player's copy needs neither this file nor a new class cache)
# BorgNet: extras of a dedicated server on CT110 (airfix-server@<name>, ops/airfix/server in the BorgNet portal repo).
#   --rcon-port=N                 a console in the Quake 3 RCON format (UDP: "\xff\xff\xff\xffrcon <password> <command>",
#                                 answers "\xff\xff\xff\xffprint\n<text>") for the portal's admin page. Only from private
#                                 addresses; the password comes from OA_RCON_PASSWORD (none: no console).
#   --rotate-rounds=N             after N rounds the next level of --level-list (0: never; the idle timer still moves it)
#   --level-list=PATH             the rotation, a level a line (# comments)
#   --state-dir=PATH --instance=NAME
#                                 <dir>/<name>.level is the level to start with, <dir>/<name>.bots a bot count set from the
#                                 console (start-airfix-server.sh reads both)
# A level change: a message to everyone, 4 s (the score window), then the process ends with EXIT_RESTART and
# start-airfix-server.sh starts it again on the new level at once. OpenAirfix joined with --connect joins again by
# itself (mission_game.rejoin_when_back).

const EXIT_RESTART := 75
const MAX_BOTS := 12
const KICKED := "You were kicked by the admin."   # mission_game: no rejoin after this
const HELP := "Commands: status, levels, nextlevel, level <name>, restartround, bots <0-12>, kick <name>, say <text>"

var df       # dogfight.gd
var game     # mission_game.gd
var sock: PacketPeerUDP = null
var password := ""
var rounds := 0
var rotating := false
var levels: Array = []
var _bad := {}   # address → time of its last wrong password (one answer a second)

func setup(d, g) -> void:
	df = d
	game = g
	levels = _read_levels(String(g.bn_level_list))
	password = OS.get_environment("OA_RCON_PASSWORD").strip_edges()
	var port := int(g.bn_rcon_port)
	if port > 0 and password != "":
		sock = PacketPeerUDP.new()
		if sock.bind(port, "0.0.0.0") != OK:
			game._log("BorgNet: konsola — nie można otworzyć UDP %d" % port)
			sock = null
		else:
			game._log("BorgNet: konsola na UDP %d" % port)
	elif port > 0:
		game._log("BorgNet: konsola wyłączona (brak OA_RCON_PASSWORD)")

static func _read_levels(path: String) -> Array:
	var out := []
	if path == "" or not FileAccess.file_exists(path):
		return out
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var l := line.strip_edges()
		if l != "" and not l.begins_with("#"):
			out.append(l)
	return out

static func _lan(ip: String) -> bool:
	if ip.begins_with("192.168.") or ip.begins_with("10.") or ip.begins_with("127.") or ip == "::1":
		return true
	if ip.begins_with("172."):
		var b := int(ip.get_slice(".", 1))
		return b >= 16 and b <= 31
	return false

func _process(_delta: float) -> void:
	if sock == null:
		return
	while sock.get_available_packet_count() > 0:
		var pkt := sock.get_packet()
		var ip := sock.get_packet_ip()
		var port := sock.get_packet_port()
		if not _lan(ip) or pkt.size() < 10 or pkt[0] != 0xff or pkt[1] != 0xff or pkt[2] != 0xff or pkt[3] != 0xff:
			continue
		var text := pkt.slice(4).get_string_from_utf8().strip_edges()
		if not text.to_lower().begins_with("rcon "):
			continue
		var rest := text.substr(5).strip_edges()
		var pw := rest.get_slice(" ", 0).trim_prefix("\"").trim_suffix("\"")
		var cmd := rest.substr(pw.length()).strip_edges() if rest.find(" ") >= 0 else ""
		if rest.begins_with("\""):   # "password" in quotes (GoldSrc style)
			var q := rest.find("\"", 1)
			pw = rest.substr(1, q - 1) if q > 0 else pw
			cmd = rest.substr(q + 1).strip_edges() if q > 0 else ""
		var now := Time.get_ticks_msec()
		if pw != password:
			if now - int(_bad.get(ip, -10000)) >= 1000:
				_bad[ip] = now
				_reply(ip, port, "Bad rcon password.")
				game._log("BorgNet: konsola — złe hasło z %s" % ip)
			continue
		game._log("BorgNet: konsola %s: %s" % [ip, cmd])
		_reply(ip, port, run(cmd))

func _reply(ip: String, port: int, text: String) -> void:
	sock.set_dest_address(ip, port)
	# one packet a ~1200 bytes, cut at line ends
	var chunk := ""
	for line in text.split("\n"):
		if chunk.length() + line.length() > 1200 and chunk != "":
			sock.put_packet(PackedByteArray([0xff, 0xff, 0xff, 0xff]) + ("print\n" + chunk).to_utf8_buffer())
			chunk = ""
		chunk += line + "\n"
	sock.put_packet(PackedByteArray([0xff, 0xff, 0xff, 0xff]) + ("print\n" + chunk).to_utf8_buffer())

func run(cmd: String) -> String:
	var verb := cmd.get_slice(" ", 0).to_lower()
	var arg := cmd.substr(verb.length()).strip_edges()
	match verb:
		"", "status":
			return _status()
		"help":
			return HELP
		"levels", "maps":
			return _levels_text()
		"nextlevel", "next", "nextmap":
			return rotate_to(next_level())
		"level", "map":
			var lv := find_level(arg)
			return rotate_to(lv) if lv != "" else "No level \"%s\". %s" % [arg, _levels_text()]
		"restartround", "restart":
			if df.over:
				return "The round is already over."
			df._end(-1, "Round restarted by the admin.")
			return "Round restarted."
		"bots":
			return set_bots(int(arg)) if arg.is_valid_int() else "bots <0-%d>" % MAX_BOTS
		"kick":
			return kick(arg)
		"say":
			if arg == "":
				return "say <text>"
			broadcast(arg)
			return "Said: " + arg
	return "Unknown command. " + HELP

func broadcast(t: String) -> void:
	t = t.substr(0, 120)
	game._push_msg(t, 6.0)
	game._log("pojedynek (sieć): komunikat serwera „%s”" % t)
	if df.net and df.net.is_server:
		df.net.send(OaNetEvent.string_event(0x08, 0xfe000000, t), true, 0, true)

static func nice(lv: String) -> String:
	return lv.replace("_", " ")

func _status() -> String:
	var lines := []
	var head := "%s | %s | round %d" % [String(game.net_gamename), nice(String(df.level)), rounds + 1]
	if int(game.bn_rotate_rounds) > 0:
		head += " of %d" % int(game.bn_rotate_rounds)
	if df.over:
		head += " | round over"
	elif float(df.timelimit) > 0.0:
		var left := maxf(0.0, float(df.timelimit) * 60.0 - (float(game.time) - float(df._round_t0)))
		head += " | %d:%02d left" % [int(left) / 60, int(left) % 60]
	lines.append(head)
	var people := []
	var bots := []
	for i in range(1, df.players.size()):
		var p: Dictionary = df.players[i]
		if p.get("leaving", false):
			continue
		var s := "%s %d/%d" % [p["name"], p["frags"], p["deaths"]]
		if df.lives > 0 and df.is_out(p):
			s += " (out)"
		(bots if p["bot"] else people).append(s)
	lines.append("Players %d: %s" % [people.size(), ", ".join(people) if people else "none"])
	lines.append("Bots %d: %s" % [bots.size(), ", ".join(bots) if bots else "none"])
	var rules := []
	if df.fraglimit > 0:
		rules.append("%d kills" % df.fraglimit)
	if df.timelimit > 0.0:
		rules.append("%d min" % int(df.timelimit))
	if df.lives > 0:
		rules.append("%d lives" % df.lives)
	if df.teamplay:
		rules.append("teams")
	lines.append("Rules: " + (", ".join(rules) if rules else "none"))
	if levels.size() > 1:
		lines.append("Next level: %s%s" % [nice(next_level()),
			(" after round %d" % int(game.bn_rotate_rounds)) if int(game.bn_rotate_rounds) > 0 else " (nextlevel)"])
	return "\n".join(lines)

func _levels_text() -> String:
	if levels.is_empty():
		return "No level list."
	var out := []
	for lv in levels:
		out.append(("> " if String(lv) == String(df.level) else "  ") + nice(lv))
	return "Levels:\n" + "\n".join(out)

func next_level() -> String:
	if levels.is_empty():
		return ""
	var i := levels.find(String(df.level))
	return String(levels[(i + 1) % levels.size()])

func find_level(q: String) -> String:
	var k := q.strip_edges().replace(" ", "_").to_lower()
	if k == "":
		return ""
	for lv in levels:
		if String(lv).to_lower() == k:
			return lv
	var hits := levels.filter(func(lv): return String(lv).to_lower().begins_with(k))
	return String(hits[0]) if hits.size() == 1 else ""

# end of a round on the server (dogfight.step): true while the server changes level instead of a new round
func round_over() -> bool:
	if rotating:
		return true
	rounds += 1
	if int(game.bn_rotate_rounds) > 0 and rounds >= int(game.bn_rotate_rounds) and levels.size() > 1:
		rotate_to(next_level())
		return true
	return false

func rotate_to(lv: String) -> String:
	if rotating:
		return "Already changing level."
	if lv == "":
		return "No level to change to."
	rotating = true
	_write_state("level", lv)
	broadcast("Next level: %s. Back in a few seconds." % nice(lv))
	game._log("BorgNet: zmiana poziomu → %s" % lv)
	get_tree().create_timer(4.0).timeout.connect(func(): get_tree().quit(EXIT_RESTART))
	return "Changing to %s; the server is back in about 6 s." % nice(lv)

func _write_state(kind: String, value: String) -> void:
	var dir := String(game.bn_state_dir)
	var inst := String(game.bn_instance)
	if dir == "" or inst == "":
		return
	var f := FileAccess.open(dir.path_join("%s.%s" % [inst, kind]), FileAccess.WRITE)
	if f:
		f.store_line(value)
		f.close()

func set_bots(n: int) -> String:
	n = clampi(n, 0, MAX_BOTS)
	var have := []
	for i in range(1, df.players.size()):
		if df.players[i]["bot"]:
			have.append(i)
	var k := 0
	for i in have:   # the first n stay or come back, the rest leave
		var p: Dictionary = df.players[i]
		if k < n:
			if p.get("leaving", false):
				p.erase("leaving")
				p["dead_t"] = float(game.time) - df.BOT_RESPAWN + 0.5 + df.BOT_STAGGER * k
		else:
			if not p.get("leaving", false):
				p["leaving"] = true
				var u := int(p.get("uid", 0))
				if u and game.actors.has(u) and game.actors[u]["alive"]:
					game.damage(u, 1e6, 0)
		k += 1
	for j in range(have.size(), n):   # new ones
		var bt: String = df.player_list[OaRand.rand() % df.player_list.size()]
		df.players.append({"name": "Bot %d" % (j + 1), "type": bt, "team": 0, "frags": 0, "deaths": 0, "uid": 0,
			"bot": true, "dead_t": float(game.time) + 0.3 + df.BOT_STAGGER * (j - have.size()), "joined": false, "net": 0})
	_write_state("bots", str(n))
	return "Bots: %d" % n

func kick(q: String) -> String:
	var k := q.strip_edges().to_lower()
	if k == "":
		return "kick <name>"
	var hit := -1
	for i in range(1, df.players.size()):
		var p: Dictionary = df.players[i]
		if p["bot"] or int(p.get("net", 0)) <= 1:
			continue
		var name := String(p["name"]).to_lower()
		if name == k:
			hit = i
			break
		if name.begins_with(k):
			hit = i if hit == -1 else -2
	if hit < 0:
		return "No player \"%s\"." % q if hit == -1 else "More than one player starts with \"%s\"." % q
	var p: Dictionary = df.players[hit]
	var cid := int(p["net"])
	var srv = df.net.server
	# KICKED first (the client then does not join again by itself, mission_game.rejoin_when_back), the cut 1 s later
	srv.put(cid, OaNetUdp.SERVER_DATA, OaNetEvent.string_event(0x08, 0xfe000000, KICKED), true, df.net.now())
	srv.flush()
	var who := String(p["name"])
	get_tree().create_timer(1.0).timeout.connect(func():
		var c = srv.conn_by_id(cid)
		if c:
			srv._send(c.ip, c.port, OaNetUdp.header(OaNetUdp.SHUTDOWN, 0, false))
			srv._drop(c)
		df.net._player_left(cid, "Kicked")
		broadcast("%s was kicked." % who))
	return "Kicked %s." % who
