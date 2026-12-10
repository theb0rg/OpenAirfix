extends RefCounted
# (no class_name: mission_game preloads it by path, so a player's synced copy needs no new class cache)
# BorgNet: level turns for the player's plane — off by default, the original's lift in turns stays (openairfix.cfg
# [sterowanie] asystent_zakretow=true turns it on, OA_LEVEL_TURNS=0 off again; Controls.level_turns).
# The key replaced poziome_zakrety (on by default for one day), so a saved poziome_zakrety=true does nothing. The original's bank step pushes the nose up by |bank|·m·f·0.014 (AirCraft.type
# 0x10004b9a…0x10004c77, the port copies it), more than full elevator (0.008 a unit) at 40° of bank, and nothing pulls
# the nose back: in the port a held turn key climbed, turned about twice as fast as the original was measured to
# (FLIGHT_MODEL.md, Etap 152: 0.48 rad/s at 0.39 rad of bank) and left the nose ~23° up for good. While the plane is
# banked and the player gives no pitch, this holds the nose at the pitch it had when the turn began: feed-forward
# against part of the bank's push plus a PD on the nose. Pitch keys, the mouse, a pad or a stick take over at once.

const FF := 0.27        # share of the bank's nose-up push taken off up front (0.014 / 0.008 per elevator unit)
const KP := 3.0         # elevator per radian of nose error
const KD := 0.6         # elevator per radian/s of nose rate
const ON_BANK := 0.09   # |bank| (sine) where the hold starts (~5°)
const OFF_BANK := 0.03  # and where it lets go, once the nose is back
const LIMIT := 1.376    # elevator the hold may use (a key gives ±1.376, as in the original)

# per plane: {"ref": nose pitch to hold, "prev": last pitch}
static var _state := {}

static func reset(ac: Node) -> void:
	_state.erase(ac.get_instance_id())

# The elevator for `ac` when the player's own pitch input is `elev` (0 = none). dt: seconds since the last call.
static func elevator(ac: Node3D, elev: float, dt: float) -> float:
	var id := ac.get_instance_id()
	if absf(elev) > 0.001:
		_state.erase(id)
		return elev
	var b := ac.global_transform.basis.orthonormalized()
	var bank := absf(b.x.y)              # sine of the bank (either wing up)
	var pitch := asin(clampf(b.z.y, -1.0, 1.0))
	var st: Dictionary = _state.get(id, {})
	if st.is_empty():
		if bank < ON_BANK:
			return 0.0
		st = {"ref": pitch, "prev": pitch}
		_state[id] = st
	var err: float = float(st["ref"]) - pitch
	var rate: float = (pitch - float(st["prev"])) / maxf(dt, 1e-4)
	st["prev"] = pitch
	if bank < OFF_BANK and absf(err) < 0.02 and absf(rate) < 0.05:
		_state.erase(id)
		return 0.0
	return clampf(-FF * bank * 0.014 / 0.008 + KP * err - KD * rate, -LIMIT, LIMIT)
