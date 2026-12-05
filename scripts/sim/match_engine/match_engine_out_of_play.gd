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
		if absf(y - W * 0.5) <= GOAL_W * 0.5:
			return {}
		var at_left: bool = x <= 0.0
		return {"line": "goal_line", "axis": "x", "side": 0.0 if at_left else L,
			"cross": Vector2(0.0 if at_left else L, clampf(y, 0.0, W))}
	if y <= 0.0 or y >= W:
		var at_top: bool = y <= 0.0
		return {"line": "touchline", "axis": "y", "side": 0.0 if at_top else W,
			"cross": Vector2(clampf(x, 0.0, L), 0.0 if at_top else W)}
	return {}


func _lock_out(sig: Dictionary, defender: int = -1) -> void:
	if out_of_play or phase != "play":
		return
	var side := str(sig.get("line", ""))
	if side == "goal_line" and defender < 0:
		defender = defending_team(ball.pos)
	var kind := "throw_in"
	var team := _throw_in_team()
	if side == "goal_line":
		if defender < 0:
			return
		if ball.last_touch_team == defender:
			kind = "corner"
			team = 1 - defender
		else:
			kind = "goal_kick"
			team = defender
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
	_clamp_ball_runoff()
	var distance := _out_distance()
	var speed: float = ball.vel.length()
	if distance >= OUT_RUNOFF_M - 0.001 or speed <= OUT_STOP_SPEED:
		_finish_out(distance, speed)
		return
	MatchPhaseConstraints.audit("out", self)


func _clamp_ball_runoff() -> void:
	var side := float(out_state.get("side", 0.0))
	if str(out_state.get("axis", "")) == "x":
		if side <= 0.0:
			ball.pos.x = clampf(ball.pos.x, -OUT_RUNOFF_M, 0.0)
			if ball.vel.x > 0.0:
				ball.vel.x = 0.0
		else:
			ball.pos.x = clampf(ball.pos.x, L, L + OUT_RUNOFF_M)
			if ball.vel.x < 0.0:
				ball.vel.x = 0.0
		return
	if side <= 0.0:
		ball.pos.y = clampf(ball.pos.y, -OUT_RUNOFF_M, 0.0)
		if ball.vel.y > 0.0:
			ball.vel.y = 0.0
	else:
		ball.pos.y = clampf(ball.pos.y, W, W + OUT_RUNOFF_M)
		if ball.vel.y < 0.0:
			ball.vel.y = 0.0


func _out_distance() -> float:
	var at: float = ball.pos.x if str(out_state.get("axis", "")) == "x" else ball.pos.y
	var side := float(out_state.get("side", 0.0))
	if side <= 0.0:
		return maxf(0.0, side - at)
	return maxf(0.0, at - side)


func _finish_out(distance: float, speed: float) -> void:
	var facts: Dictionary = out_state.duplicate(true)
	facts["distance"] = distance
	facts["speed"] = speed
	var spot := _out_restart_spot(facts)
	facts["spot"] = spot
	out_of_play = false
	out_state = {}
	_start_restart(str(facts["kind"]), int(facts["team"]), spot, -1.0, false, facts)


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
