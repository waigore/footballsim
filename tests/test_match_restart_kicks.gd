extends GdToolsTest


func _eng(seed: int) -> RefCounted:
	var eng := TestEngineBoot.match(seed)
	eng.phase = "play"
	return eng


func _outfield(eng, t: int, skip_id: int = -1):
	for p in eng.players:
		if p.team == t and not p.is_gk and not p.sent_off and p.id != skip_id:
			return p
	return null


func _has_event(eng, kind: String) -> bool:
	for e in eng.events:
		if str(e.get("type", "")) == kind:
			return true
	return false


func test_a_kickoff_with_a_mate_nearby_passes_the_ball() -> void:
	var eng := _eng(401)
	eng._start_restart("kickoff", 0, Vector2(eng.L * 0.5, eng.W * 0.5))
	var taker = eng.by_id.get(int(eng.restart["taker"]), null)
	var before := int(taker.stats["passes"])
	eng._execute_restart()
	assert_eq(eng.phase, "play", "the kickoff did not return play")
	assert_eq(int(taker.stats["passes"]), before + 1,
		"the kickoff did not pass to a nearby mate")


func test_a_kickoff_with_no_mate_keeps_the_ball() -> void:
	var eng := _eng(402)
	eng._start_restart("kickoff", 0, Vector2(eng.L * 0.5, eng.W * 0.5))
	var taker = eng.by_id.get(int(eng.restart["taker"]), null)
	for p in eng.players:
		if p.team == 0 and p.id != taker.id:
			p.sent_off = true
	var before := int(taker.stats["passes"])
	eng._execute_restart()
	assert_eq(int(eng.ball.owner_id), int(taker.id),
		"a lone taker did not keep the kickoff ball")
	assert_eq(int(taker.stats["passes"]), before,
		"a lone taker passed to nobody")


func test_a_throw_in_marks_the_play_kind() -> void:
	var eng := _eng(403)
	var spot := Vector2(2.0, 20.0)
	eng._start_restart("throw_in", 0, spot)
	var taker = eng.by_id.get(int(eng.restart["taker"]), null)
	var mate = _outfield(eng, 0, taker.id)
	mate.pos = spot + Vector2(8.0, 0.0)
	mate.target = mate.pos
	eng._execute_restart()
	assert_eq(str(eng.ball.last_play_kind), "throw_in",
		"the throw-in did not record its play kind")
	assert_eq(eng.phase, "play", "the throw-in did not return play")


func test_a_goal_kick_clears_long_without_possession() -> void:
	var eng := _eng(404)
	eng._start_restart("goal_kick", 0, Vector2(0.0, 0.0))
	eng.live_style[0]["possession"] = 0.4
	eng._execute_restart()
	assert_eq(eng.phase, "play", "the goal kick did not return play")
	assert_gt(eng.ball.vel.length(), 0.0, "the direct goal kick did not clear the ball")


func test_a_goal_kick_finds_a_short_outlet_with_possession() -> void:
	var eng := _eng(405)
	eng._start_restart("goal_kick", 0, Vector2(0.0, 0.0))
	var gk = eng.by_id.get(int(eng.restart["taker"]), null)
	var mate = _outfield(eng, 0)
	mate.pos = Vector2(gk.pos.x + 12.0, gk.pos.y)
	mate.target = mate.pos
	eng.live_style[0]["possession"] = 0.9
	var before := int(gk.stats["passes"])
	eng._execute_restart()
	assert_eq(int(gk.stats["passes"]), before + 1,
		"a possession goal kick did not use its short outlet")


func test_a_short_corner_reaches_a_nearby_runner() -> void:
	var eng := _eng(406)
	MatchManagerTactics.apply(eng.manager, 0, {"corner": "short"}, "test")
	var flag := Vector2(eng.L, 0.0)
	eng._start_restart("corner", 0, flag)
	var taker = eng.by_id.get(int(eng.restart["taker"]), null)
	var runner = _outfield(eng, 0, taker.id)
	runner.pos = flag + Vector2(-eng.attacking_dir(0) * 6.0, 0.0)
	runner.target = runner.pos
	eng._execute_restart()
	assert_eq(str(eng.restart["kick"]["kind"]), "pass",
		"a short corner with a nearby runner did not pass short")
	assert_eq(str(eng.restart["kick"]["routine"]), "short",
		"the short corner lost its routine")


func test_a_far_post_corner_crosses_and_counts() -> void:
	var eng := _eng(407)
	var before := int(eng.stats[0].get("crosses", 0))
	eng._start_restart("corner", 0, Vector2(eng.L, 0.0))
	eng._execute_restart()
	assert_eq(str(eng.restart["kick"]["kind"]), "cross",
		"the far-post corner did not cross")
	assert_eq(int(eng.stats[0]["crosses"]), before + 1,
		"the cross was not counted")


func test_a_penalty_is_taken_and_announced() -> void:
	var eng := _eng(408)
	eng._start_restart("penalty", 0, eng.penalty_spot_pos(0))
	eng._execute_restart()
	assert_eq(str(eng.restart["kick"]["kind"]), "penalty",
		"the penalty lost its kick kind")
	assert_true(_has_event(eng, "penalty_taken"),
		"the penalty was not announced")
	assert_eq(eng.phase, "play", "the penalty did not return play")
