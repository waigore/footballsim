extends "res://scripts/sim/match_engine/match_engine_core.gd"


func _penalty_touch_by(p: MatchPlayer) -> bool:
	if not penalty_live or p == null:
		return false
	if p.id != penalty_live_taker_id:
		penalty_live = false
		return false
	penalty_live = false
	taker_second_touch = true
	penalty_double_pending = true
	p.has_ball = false
	ball.owner_id = -1
	ball.vel = Vector2.ZERO
	ball.vz = 0.0
	ball.z = 0.0
	return true


func _note_touch(p: MatchPlayer) -> void:
	if p == null:
		return
	if penalty_live and p.id != penalty_live_taker_id:
		penalty_live = false
	var team: int = clampi(int(p.team), 0, 1)
	ball.last_touch_id = p.id
	ball.last_touch_team = team
	ball.last_touch_fair = true
	ball.fair_touch_id = p.id
	ball.fair_touch_team = team
	ball.last_touch_time = clock
	ball.shot_save_p = -1.0
	ball.shot_branch = ""
	(ball.last_touch_by_team as Array)[team] = p.id
	(ball.last_touch_time_by_team as Array)[team] = clock
	if clock < float(recovery_until.get(p.id, -1.0)) - MatchContact.LOCKOUT_EPS:
		recovery_breaches += 1
	if phase == "play" and not out_of_play:
		_note_duel_touch(p)


func _note_duel_touch(p: MatchPlayer) -> void:
	if directed:
		return
	var a: int = int(duel_state.get("a", -1))
	var b: int = int(duel_state.get("b", -1))
	var team: int = int(duel_state.get("team", -1))
	if a >= 0 and p.id != a and (b < 0 or p.id != b) \
			and (b >= 0 or p.team == team):
		_reset_duel()
	duel_state = MatchContact.duel_touch(duel_state, p.id, p.team, clock)


func _reset_duel(resolved: bool = false, backstop: String = "",
		reason: String = "event", extra: Dictionary = {}) -> void:
	var b: int = int(duel_state.get("b", -1))
	if b >= 0 and MatchContactConstraints.enabled and not directed:
		var record: Dictionary = {
			"active": true, "resolved": resolved, "backstop": backstop,
			"reason": reason,
			"elapsed": clock - float(duel_state.get("started", clock)),
			"transfers": int(duel_state.get("transfers", 0)),
		}
		for key in extra.keys():
			record[key] = extra[key]
		MatchContactConstraints.audit("duel", record)
	duel_state = {}


func _arm_keeper_feet_guard(gk: MatchPlayer) -> void:
	if gk == null or ball.owner_id != gk.id:
		return
	keeper_feet_guard_id = gk.id
	keeper_feet_guard_until = clock + KEEPER_FEET_GUARD
	MatchKeeperChecks.audit("contest", {"protected": true, "stripped": false,
		"touch_transferred": false, "armed": true})


func _clear_keeper_feet_guard() -> void:
	if keeper_feet_guard_id < 0:
		return
	if ball.owner_id != keeper_feet_guard_id:
		keeper_feet_guard_id = -1
		keeper_feet_guard_until = -1.0


func _keeper_feet_protected(p: MatchPlayer) -> bool:
	if p == null or not p.is_gk:
		return false
	return p.id == keeper_feet_guard_id and clock < keeper_feet_guard_until \
		and p.hand_since < 0.0


func _keeper_held(p: MatchPlayer) -> bool:
	return p != null and p.is_gk and p.hand_since >= 0.0


func _note_play(p: MatchPlayer, kind: String) -> void:
	if p == null:
		return
	ball.last_play_id = p.id
	ball.last_play_team = p.team
	ball.last_play_kind = kind
	ball.last_play_time = clock
	if p.is_gk:
		p.hand_since = -1.0


func _forget_touches() -> void:
	(ball.last_touch_by_team as Array)[0] = -1
	(ball.last_touch_by_team as Array)[1] = -1
	(ball.last_touch_time_by_team as Array)[0] = -10.0
	(ball.last_touch_time_by_team as Array)[1] = -10.0
