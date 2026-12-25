class_name MatchContact
extends RefCounted


const NEUTRAL := 0.535


const TACKLE_SPAN := 0.16
const FOUL_SPAN := 1.20
const TACKLE_CHANCE_SCALE := 0.074
const FOUL_CHANCE_SCALE := 0.65

const PLAY_ON_INSET := 0.35

const CARRIER_RECOVERY_LOCKOUT := 0.95
const MISSED_TACKLE_LOCKOUT := 0.75
const CLEAN_TACKLE_LOCKOUT := 0.0
const KNOCK_LOOSE_LOCKOUT := 0.28
const CLEAN_ACTION_TIME := 0.25
const CLEAN_SHARE_BASE := 0.35
const CLEAN_SHARE_DEF := 0.40
const CLEAN_SHARE_MIN := 0.35
const CLEAN_SHARE_MAX := 0.75
const KNOCK_START_OFFSET := 0.45
const KNOCK_SPEED_MIN := 4.5
const KNOCK_SPEED_MAX := 7.0
const KNOCK_SPREAD := 0.45

const DUEL_BACKSTOP := 3.0
const DUEL_CEILING := 3.5
const DUEL_TRANSFER_MIN := 2
const DUEL_FOUL_SHARE := 0.30
const DUEL_CLEAR_LOCKOUT := 0.85
const DUEL_CLEAR_SPEED_MIN := 8.0
const DUEL_CLEAR_SPEED_MAX := 11.5
const DUEL_CLEAR_VZ_MIN := 0.8
const DUEL_CLEAR_VZ_MAX := 1.8
const DUEL_CLEAR_Z := 0.2
const DUEL_SEPARATION := 3.5
const DUEL_SPREAD := 0.45
const DUEL_TICK := 1.0 / 60.0
const LOCKOUT_EPS := 0.001
const DUEL_HOLD_RESET := 1.2


static func tackle_bonus(style: Dictionary) -> float:
	return (bar(style) - NEUTRAL) * TACKLE_SPAN


static func foul_multiplier(style: Dictionary) -> float:
	return 1.0 + (bar(style) - NEUTRAL) * FOUL_SPAN


static func bar(style: Dictionary) -> float:
	return clampf(float(style.get("aggression", NEUTRAL)), 0.0, 1.0)


static func clean_share(def_skill: float) -> float:
	return clampf(CLEAN_SHARE_BASE + clampf(def_skill, 0.0, 1.0) * CLEAN_SHARE_DEF,
		CLEAN_SHARE_MIN, CLEAN_SHARE_MAX)


static func tackle_release(chance: float, roll: float, def_skill: float) -> String:
	if roll < chance * clean_share(def_skill):
		return "clean"
	return "loose"


static func tackler_lockout(release: String) -> float:
	if release == "clean":
		return CLEAN_TACKLE_LOCKOUT
	if release == "loose":
		return KNOCK_LOOSE_LOCKOUT
	return MISSED_TACKLE_LOCKOUT


static func knock_direction(tackler: Vector2, carrier: Vector2, attack_dir: int,
		own_goal: Vector2, own_box: bool, lateral: float) -> Vector2:
	var away: Vector2 = tackler - carrier
	if away.length() < 0.0001:
		away = Vector2(float(attack_dir), 0.0)
	away = away.normalized()
	var base: Vector2 = away
	var keep_out := Vector2.ZERO
	if own_box:
		var goal_away: Vector2 = tackler - own_goal
		if goal_away.length() > 0.0001:
			keep_out = goal_away.normalized()
			if base.dot(keep_out) < 0.0:
				base = _side_toward(base, keep_out)
			else:
				base = (base * 0.65 + keep_out * 0.35).normalized()
	var dir: Vector2 = base.rotated(lateral)
	if dir.dot(away) < 0.0:
		dir = base
	if own_box and keep_out != Vector2.ZERO and dir.dot(keep_out) < 0.0:
		dir = base
	return dir.normalized()


static func duel_clear_direction(ball_pos: Vector2, pair_mid: Vector2, attack_dir: int,
		own_goal: Vector2, in_box: bool, lateral: float) -> Vector2:
	var outward: Vector2 = ball_pos - pair_mid
	if outward.length() < 0.0001:
		outward = Vector2(float(attack_dir), 0.0)
	outward = outward.normalized()
	var base: Vector2 = outward
	var keep_out := Vector2.ZERO
	if in_box:
		var goal_away: Vector2 = ball_pos - own_goal
		if goal_away.length() > 0.0001:
			keep_out = goal_away.normalized()
			if base.dot(keep_out) < 0.0:
				base = _side_toward(base, keep_out)
			else:
				base = (base * 0.65 + keep_out * 0.35).normalized()
	var dir: Vector2 = base.rotated(lateral)
	if dir.dot(outward) < 0.0:
		dir = base
	if in_box and keep_out != Vector2.ZERO and dir.dot(keep_out) < 0.0:
		dir = base
	return dir.normalized()


static func _side_toward(base: Vector2, bias: Vector2) -> Vector2:
	var side: Vector2 = bias - base * bias.dot(base)
	if side.length() > 0.0001:
		return side.normalized()
	return Vector2(-base.y, base.x).normalized()


static func duel_touch(state: Dictionary, player_id: int, team: int, clock: float) -> Dictionary:
	var a: int = int(state.get("a", -1))
	var b: int = int(state.get("b", -1))
	var pair_team: int = int(state.get("team", -1))
	var last: int = int(state.get("last", -1))
	var started: float = float(state.get("started", -1.0))
	var transfers: int = int(state.get("transfers", 0))
	if a < 0:
		return {"a": player_id, "b": -1, "team": team, "last": player_id,
			"started": -1.0, "transfers": 0, "touched": clock}
	if player_id == a or (b >= 0 and player_id == b):
		if last >= 0 and player_id != last:
			transfers += 1
			last = player_id
		return {"a": a, "b": b, "team": pair_team, "last": last,
			"started": started, "transfers": transfers, "touched": clock}
	if b < 0 and team != pair_team:
		return {"a": a, "b": player_id, "team": pair_team, "last": player_id,
			"started": clock, "transfers": 1, "touched": clock}
	return {"a": player_id, "b": -1, "team": team, "last": player_id,
		"started": -1.0, "transfers": 0, "touched": clock}


static func duel_due(elapsed: float, transfers: int) -> bool:
	if elapsed >= DUEL_CEILING - DUEL_TICK * 0.5:
		return true
	return transfers >= DUEL_TRANSFER_MIN and elapsed >= DUEL_BACKSTOP - DUEL_TICK * 0.5


static func reachable_point(body: Vector2, target: Vector2, stretch: float) -> Vector2:
	var gap: Vector2 = target - body
	var gap_len: float = gap.length()
	if gap_len <= stretch or gap_len < 0.0001:
		return target
	return body + gap / gap_len * stretch


static func deflect(incoming: Vector2, normal: Vector2, inward: Vector2,
		speed: float) -> Vector2:
	var axis: Vector2 = normal
	if axis.length() < 0.0001:
		axis = inward
	if axis.length() < 0.0001:
		return incoming.normalized() * speed
	var out: Vector2 = incoming.bounce(axis.normalized())
	if out.length() < 0.0001 or out.dot(inward) < 0.0:
		out = inward
	return out.normalized() * speed
