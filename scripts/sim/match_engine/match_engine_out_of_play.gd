extends "res://scripts/sim/match_engine/match_engine_rules.gd"


func _lock_ball_out() -> bool:
	if out_of_play or phase != "play":
		return false
	var sig := _ball_out_signal()
	if sig.is_empty():
		return false
	_lock_out(sig)
	return out_of_play


func _ball_out_signal() -> Dictionary:
	if out_of_play or phase != "play":
		return {}
	var x: float = ball.pos.x
	var y: float = ball.pos.y
	if x <= 0.0 or x >= L:
		var goal_line: float = 0.0 if x <= 0.0 else L
		var cross: Vector2 = MatchStats.goal_plane_point(ball.pos, ball.vel, ball.z,
			ball.vz, goal_line)
		if absf(cross.x - W * 0.5) <= GOAL_W * 0.5 + MatchStats.FRAME_R:
			return {}
		return {"line": "goal_line", "axis": "x", "side": goal_line,
			"cross": Vector2(goal_line, clampf(cross.x, 0.0, W))}
	if y <= 0.0 or y >= W:
		var at_top: bool = y <= 0.0
		return {"line": "touchline", "axis": "y", "side": 0.0 if at_top else W,
			"cross": Vector2(clampf(x, 0.0, L), 0.0 if at_top else W)}
	return {}


func _lock_out(sig: Dictionary, defender: int = -1) -> void:
	if out_of_play or phase != "play":
		return
	_reset_duel()
	var side := str(sig.get("line", ""))
	if side == "goal_line" and defender < 0:
		defender = defending_team(ball.pos)
	var kind := "throw_in"
	var team := _throw_in_team()
	if side == "goal_line":
		if defender < 0:
			return
		var restart := MatchGoalLineSheet.goal_line_restart(defender, int(ball.last_touch_team))
		kind = str(restart["kind"])
		team = int(restart["team"])
	out_of_play = true
	out_state = {
		"line": side, "axis": str(sig.get("axis", "")),
		"side": float(sig.get("side", 0.0)),
		"cross": sig.get("cross", ball.pos),
		"kind": kind, "team": team, "defender": defender,
		"last_touch": int(ball.last_touch_team),
		"possession": int(possession_team), "loose": bool(possession_loose),
		"touch_id": int(ball.last_touch_id), "touch_time": float(ball.last_touch_time),
		"clock": float(clock),
	}
	if trace_enabled:
		_trace("out_of_play", out_state)
	ball.owner_id = -1
	ball.planned_goal = false
	ball.shot_team = -1
	ball.loose_t = 0.0
	ball.spin = 0.0
	MatchPhaseConstraints.audit("out", self)


func _throw_in_team() -> int:
	if ball.last_touch_team >= 0:
		return 1 - ball.last_touch_team
	if not possession_loose and possession_team >= 0 and possession_team <= 1:
		return 1 - possession_team
	return 1


func _update_out(_dt: float) -> void:
	if not out_of_play:
		return
	var step := MatchOutSheet.coast_step(ball.pos, ball.vel, out_state, L, W,
		OUT_RUNOFF_M, OUT_STOP_SPEED)
	var pos: Vector2 = step["pos"]
	var vel: Vector2 = step["vel"]
	ball.pos = pos
	ball.vel = vel
	if bool(step["finish"]):
		_finish_out(float(step["distance"]), float(step["speed"]))
		return
	MatchPhaseConstraints.audit("out", self)


func _finish_out(distance: float, speed: float) -> void:
	var facts: Dictionary = out_state.duplicate(true)
	facts["distance"] = distance
	facts["speed"] = speed
	facts["end_pos"] = ball.pos
	facts["end_z"] = ball.z
	var spot := _out_restart_spot(facts)
	facts["spot"] = spot
	out_of_play = false
	out_state = {}
	_start_restart(str(facts["kind"]), int(facts["team"]), spot, false, facts)


func _out_restart_spot(facts: Dictionary) -> Vector2:
	var kind := str(facts.get("kind", ""))
	var team := int(facts.get("team", 0))
	var cross: Vector2 = facts.get("cross", ball.pos)
	match kind:
		"corner":
			return Vector2(float(facts.get("side", 0.0)),
				0.0 if cross.y < W * 0.5 else W)
		"goal_kick":
			return goal_kick_pos(team)
		"throw_in":
			return Vector2(clampf(cross.x, 0.5, L - 0.5), float(facts.get("side", 0.0)))
	return ball.pos
