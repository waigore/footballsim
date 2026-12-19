class_name MatchPhaseGoalLineChecks
extends RefCounted


const ID_OUT_END := "C-PHASE-38"
const ID_WOODWORK := "C-PHASE-39"
const EPS := 0.01


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func end_lock(engine: MatchEngine, out: Dictionary) -> Array:
	if str(out.get("line", "")) != "goal_line":
		return []
	var found: Array = []
	var defender := int(out.get("defender", -1))
	if defender < 0 or defender > 1:
		found.append(breach(ID_OUT_END, "a goal-line exit named no defending side"))
		return found
	var expected: float = engine.own_goal_pos(defender).x
	var side := float(out.get("side", 0.0))
	var cross: Vector2 = out.get("cross", Vector2.ZERO)
	if absf(side - expected) > EPS:
		found.append(breach(ID_OUT_END,
			"the goal-line exit locked to x=%.2f, not the defending side's own line %.2f"
			% [side, expected]))
	if absf(cross.x - side) > EPS:
		found.append(breach(ID_OUT_END,
			"the locked crossing sat on x=%.2f off the exit line %.2f" % [cross.x, side]))
	if cross.y < -EPS or cross.y > engine.W + EPS:
		found.append(breach(ID_OUT_END, "the locked crossing left the pitch width"))
	var ball_x: float = engine.ball.pos.x
	if side <= 0.0:
		if ball_x > EPS:
			found.append(breach(ID_OUT_END,
				"a left goal-line exit snapped the ball to x=%.2f" % ball_x))
	else:
		if ball_x < engine.L - EPS:
			found.append(breach(ID_OUT_END,
				"a right goal-line exit snapped the ball to x=%.2f" % ball_x))
	return found


static func restart_end_lock(out: Dictionary, defender_line: float) -> Array:
	if str(out.get("line", "")) != "goal_line":
		return []
	var found: Array = []
	var side := float(out.get("side", 0.0))
	var cross: Vector2 = out.get("cross", Vector2.ZERO)
	if absf(cross.x - side) > EPS:
		found.append(breach(ID_OUT_END,
			"a goal-line exit locked its crossing on x=%.2f off its line %.2f"
			% [cross.x, side]))
	if defender_line >= -0.01 and absf(side - defender_line) > EPS:
		found.append(breach(ID_OUT_END,
			"a goal-line exit restarted at x=%.2f, not the defending side's own line %.2f"
			% [side, defender_line]))
	return found


static func verdict_checks(facts: Dictionary) -> Array:
	if facts.is_empty():
		return []
	var found: Array = []
	var cross: Vector2 = facts.get("cross", Vector2.ZERO)
	var goal_y := float(facts.get("goal_y", MatchPitchSheet.W * 0.5))
	var goal_w := float(facts.get("goal_w", MatchPitchSheet.GOAL_W))
	var goal_h := float(facts.get("goal_h", MatchPitchSheet.GOAL_H))
	var branch := str(facts.get("shot_branch", ""))
	var planned := bool(facts.get("planned_goal", false))
	var verdict := str(facts.get("verdict", ""))
	var in_mouth: bool = absf(cross.x - goal_y) <= goal_w * 0.5 and cross.y <= goal_h
	var frame: String = MatchStats.frame_hit(goal_y, goal_w, goal_h, cross.x, cross.y)
	if verdict == "goal_mouth":
		if not in_mouth:
			found.append(breach(ID_WOODWORK,
				"a crossing outside the goal mouth resolved as goal_mouth"))
		if branch == "miss":
			found.append(breach(ID_WOODWORK, "a miss branch leaked into the goal mouth"))
		if branch == "frame":
			found.append(breach(ID_WOODWORK, "a frame branch leaked into the goal mouth"))
	elif verdict == "post" or verdict == "bar":
		if planned:
			found.append(breach(ID_WOODWORK, "a planned goal was denied by the frame"))
		if branch == "miss":
			found.append(breach(ID_WOODWORK, "a miss branch consulted the frame"))
		if frame != verdict:
			found.append(breach(ID_WOODWORK,
				"a %s verdict sat off the %.2f m frame band"
				% [verdict, MatchStats.FRAME_R]))
	elif verdict == "out":
		if in_mouth and branch != "miss" and branch != "frame":
			found.append(breach(ID_WOODWORK,
				"a goal-mouth crossing with an allowed branch resolved as out"))
		if frame != "" and not (planned or branch == "miss"):
			found.append(breach(ID_WOODWORK,
				"a crossing inside the frame band resolved as out"))
	else:
		found.append(breach(ID_WOODWORK,
			"the goal line produced an unknown verdict %s" % verdict))
	return found


static func woodwork_checks(facts: Dictionary) -> Array:
	if facts.is_empty():
		return []
	var goal_team := int(facts.get("goal_team", -1))
	if goal_team < 0 or goal_team > 1:
		return [breach(ID_WOODWORK, "a woodwork resolution named no goal side")]
	var found: Array = []
	var shooting: int = 1 - goal_team
	var frame := str(facts.get("frame", ""))
	var goal_line := float(facts.get("goal_line", 0.0))
	var branch := str(facts.get("shot_branch", ""))
	var planned := bool(facts.get("planned_goal", false))
	var credited := bool(facts.get("credited", false))
	var attacking_last := int(facts.get("last_touch_team", -1)) == shooting
	var before := int(facts.get("woodwork_before", 0))
	var after := int(facts.get("woodwork_after", 0))
	if frame != "post" and frame != "bar":
		found.append(breach(ID_WOODWORK, "a frame hit resolved off neither post nor bar"))
	if planned:
		found.append(breach(ID_WOODWORK, "a planned goal was denied by the frame"))
	if branch == "miss":
		found.append(breach(ID_WOODWORK, "a miss branch was credited as woodwork"))
	if attacking_last:
		if not credited or after != before + 1:
			found.append(breach(ID_WOODWORK,
				"an attacking frame hit was not credited as woodwork"))
	else:
		if credited or after != before:
			found.append(breach(ID_WOODWORK,
				"a defending last touch was credited as woodwork"))
		return found
	if not credited:
		return found
	var pos: Vector2 = facts.get("rebound_pos", Vector2.ZERO)
	var vel: Vector2 = facts.get("rebound_vel", Vector2.ZERO)
	var incoming: Vector2 = facts.get("incoming_vel", Vector2.ZERO)
	var into_play: float = -signf(goal_line - MatchPitchSheet.L * 0.5)
	var inside_depth: float = (pos.x - goal_line) * into_play
	if absf(inside_depth - 0.55) > 0.02:
		found.append(breach(ID_WOODWORK,
			"the woodwork rebound started %.2f m inside the goal line" % inside_depth))
	var share: float = 0.45 if frame == "bar" else 0.55
	if absf(vel.x - into_play * absf(incoming.x) * share) > 0.05:
		found.append(breach(ID_WOODWORK,
			"the woodwork rebound left at vx=%.2f, not inward" % vel.x))
	if not bool(facts.get("shot_cleared", false)):
		found.append(breach(ID_WOODWORK, "the woodwork rebound kept the shot state"))
	if str(facts.get("ball_branch", "")) != "" or bool(facts.get("ball_planned_goal", true)):
		found.append(breach(ID_WOODWORK,
			"the woodwork rebound left the shot branch on the ball"))
	if bool(facts.get("out_of_play", false)):
		found.append(breach(ID_WOODWORK, "the woodwork rebound left the ball out of play"))
	return found
