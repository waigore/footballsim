class_name MatchPhaseOutConstraints
extends RefCounted


const ID_OUT := "C-PHASE-17"
const ID_COAST := "C-PHASE-18"
const ID_OUT_SNAP := "C-PHASE-19"
const ID_OUT_KIND := "C-PHASE-20"
const ID_OUT_SPOT := "C-PHASE-21"
const ID_OUT_END := MatchPhaseGoalLineChecks.ID_OUT_END
const OUT_RUNOFF_M := 3.0
const OUT_STOP_SPEED := 0.05
const FIELD_L := 105.0
const FIELD_W := 68.0
const SIX_YARD_X := 5.5


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func live(engine: MatchEngine) -> Array:
	var out: Dictionary = engine.out_state
	if out.is_empty():
		return []
	var found: Array = []
	var ball_pos: Vector2 = engine.ball.pos
	var axis := str(out.get("axis", ""))
	var side := float(out.get("side", 0.0))
	var at: float = ball_pos.x if axis == "x" else ball_pos.y
	var outside: float = side - at if side <= 0.0 else at - side
	if str(engine.phase) != "play":
		found.append(breach(ID_OUT, "the ball was out but the phase left play"))
	if int(engine.ball.owner_id) >= 0:
		found.append(breach(ID_OUT, "the ball was claimed while out of play"))
	if int(engine.ball.last_touch_id) != int(out.get("touch_id", -1)) \
			or absf(float(engine.ball.last_touch_time) - float(out.get("touch_time", 0.0))) > 0.001:
		found.append(breach(ID_OUT, "the ball was touched after it went out"))
	if outside < -0.001:
		found.append(breach(ID_OUT, "the ball returned inside the line while out of play"))
	if outside > OUT_RUNOFF_M + 0.001:
		found.append(breach(ID_COAST, "the run-off reached %.2f m, past the %.1f m cap"
			% [outside, OUT_RUNOFF_M]))
	if str(out.get("line", "")) == "goal_line":
		found.append_array(MatchPhaseGoalLineChecks.end_lock(engine, out))
	return found


static func restart_checks(kind: String, team: int, pos: Vector2,
		out: Dictionary, defender_line: float = -1.0) -> Array:
	var found: Array = []
	var line := str(out.get("line", ""))
	var side := float(out.get("side", 0.0))
	var cross: Vector2 = out.get("cross", Vector2.ZERO)
	var last_touch := int(out.get("last_touch", -1))
	var defender := int(out.get("defender", -1))
	var possession := int(out.get("possession", -1))
	var loose := bool(out.get("loose", true))
	var expected_kind := "throw_in"
	var expected_team := 1
	if line == "goal_line":
		if defender < 0:
			found.append(breach(ID_OUT_KIND, "a goal-line exit named no defending side"))
		elif last_touch == defender:
			expected_kind = "corner"
			expected_team = 1 - defender
		else:
			expected_kind = "goal_kick"
			expected_team = defender
	elif line == "touchline":
		if last_touch >= 0:
			expected_team = 1 - last_touch
		elif not loose and possession >= 0 and possession <= 1:
			expected_team = 1 - possession
		else:
			expected_team = 1
	else:
		found.append(breach(ID_OUT_KIND, "an exit named an unknown line %s" % line))
	if kind != expected_kind:
		found.append(breach(ID_OUT_KIND, "a %s exit gave a %s, not a %s"
			% [line, kind, expected_kind]))
	if team != expected_team:
		found.append(breach(ID_OUT_KIND, "the %s went to side %d, not side %d"
			% [kind, team, expected_team]))
	var distance := float(out.get("distance", 0.0))
	var speed := float(out.get("speed", 999.0))
	if distance < OUT_RUNOFF_M - 0.01 and speed > OUT_STOP_SPEED + 0.01:
		found.append(breach(ID_OUT_SNAP, "the restart snapped at %.2f m and %.2f m/s"
			% [distance, speed]))
	found.append_array(_spot_checks(kind, pos, side, cross))
	if line == "goal_line":
		found.append_array(MatchPhaseGoalLineChecks.restart_end_lock(out, defender_line))
	return found


static func _spot_checks(kind: String, pos: Vector2, side: float,
		cross: Vector2) -> Array:
	var found: Array = []
	match kind:
		"corner":
			if absf(pos.x - side) > 0.01:
				found.append(breach(ID_OUT_SPOT, "a corner stood %.2f m off the crossed goal line"
					% absf(pos.x - side)))
			var flag := 0.0 if cross.y < FIELD_W * 0.5 else FIELD_W
			if absf(pos.y - flag) > 0.01:
				found.append(breach(ID_OUT_SPOT, "a corner stood %.2f m off the flag"
					% absf(pos.y - flag)))
		"goal_kick":
			if absf(absf(pos.x - side) - SIX_YARD_X) > 0.01:
				found.append(breach(ID_OUT_SPOT, "a goal kick stood %.2f m off its goal line"
					% absf(pos.x - side)))
			if absf(pos.y - FIELD_W * 0.5) > 0.01:
				found.append(breach(ID_OUT_SPOT, "a goal kick was not central"))
		"throw_in":
			if absf(pos.y - side) > 0.01:
				found.append(breach(ID_OUT_SPOT, "a throw-in was not on the crossed touchline"))
			var along: float = clampf(cross.x, 0.5, FIELD_L - 0.5)
			if absf(pos.x - along) > 0.01:
				found.append(breach(ID_OUT_SPOT, "a throw-in stood %.2f m off the crossing"
					% absf(pos.x - along)))
	return found
