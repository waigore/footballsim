extends GdToolsTest


const L := 105.0
const W := 68.0


func _rng(seed_in: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_in
	return r


func _player(id_in: int, team: int, pos: Vector2, number: int = 9,
		is_gk: bool = false, sho: int = 70, ovr: int = 70) -> MatchPlayer:
	var p := MatchPlayer.new()
	p.id = id_in
	p.team = team
	p.number = number
	p.is_gk = is_gk
	p.role = "GK" if is_gk else "ST"
	p.pos = pos
	p.target = pos
	p.attr = {"sho": sho, "ovr": ovr}
	p.gk = {"kic": 64}
	return p


func test_a_kickoff_with_a_mate_nearby_passes_the_ball() -> void:
	var taker := _player(1, 0, Vector2(L * 0.5, W * 0.5), 9)
	var mate := _player(2, 0, Vector2(L * 0.5 - 7.0, W * 0.5), 8)
	var gk := _player(3, 0, Vector2(5.0, W * 0.5), 1, true)
	var plan := MatchRestartSheet.kickoff_plan([taker, mate, gk], taker, 0, 1,
		_rng(401))
	assert_eq(str(plan["action"]), "pass", "the kickoff did not pick a pass")
	assert_eq(int((plan["mate"] as MatchPlayer).id), mate.id,
		"the kickoff did not pass to the nearby mate")
	var target: Vector2 = plan["target"]
	assert_almost_eq(target.x, mate.pos.x - 2.0, 0.001,
		"the kickoff pass was not aimed at the mate")
	assert_almost_eq(target.y, mate.pos.y, 1.0,
		"the kickoff pass drifted off the mate")


func test_a_kickoff_with_no_mate_keeps_the_ball() -> void:
	var taker := _player(1, 0, Vector2(L * 0.5, W * 0.5), 9)
	var gk := _player(3, 0, Vector2(5.0, W * 0.5), 1, true)
	var plan := MatchRestartSheet.kickoff_plan([taker, gk], taker, 0, 1, _rng(402))
	assert_eq(str(plan["action"]), "claim", "a lone taker did not keep the ball")
	assert_eq(plan["mate"], null, "a lone taker found a phantom mate")


func test_a_throw_in_marks_the_play_kind() -> void:
	var spot := Vector2(2.0, 20.0)
	var taker := _player(1, 0, spot, 2)
	var mate := _player(2, 0, spot + Vector2(10.0, 0.0), 5)
	var plan := MatchRestartSheet.throw_in_plan([taker, mate], taker, 0, 1)
	assert_eq(str(plan["play_kind"]), "throw_in",
		"the throw-in did not record its play kind")
	assert_eq(str(plan["action"]), "pass", "the throw-in did not find its mate")
	assert_eq(int((plan["mate"] as MatchPlayer).id), mate.id,
		"the throw-in picked the wrong mate")
	assert_true(bool(plan["lofted"]), "the throw-in was not lofted")
	assert_true(not bool(plan["mark_offside"]),
		"the throw-in marked offside")
	var lone := MatchRestartSheet.throw_in_plan([taker], taker, 0, 1)
	assert_eq(str(lone["action"]), "claim",
		"a throw-in with no mate did not keep the ball")
	assert_eq(str(lone["play_kind"]), "throw_in",
		"a lone throw-in dropped its play kind")


func test_a_goal_kick_clears_long_without_possession() -> void:
	var taker := _player(1, 0, MatchPitchSheet.goal_kick_pos(1), 1, true)
	var mate := _player(2, 0, Vector2(17.5, W * 0.5), 5)
	var plan := MatchRestartSheet.goal_kick_plan([taker, mate], taker, 0, 1,
		{"possession": 0.4}, _rng(404))
	assert_eq(str(plan["action"]), "clear",
		"a low-possession goal kick did not clear long")
	var aim: Vector2 = plan["aim"]
	assert_gt(aim.x, taker.pos.x, "the goal-kick clear did not go forward")
	var landing: Vector2 = MatchRestartSheet.keeper_clear_point(
		taker.pos, taker.gk, aim, _rng(404))
	var kick := MatchRestartSheet.clear_ball_velocity(taker.pos, landing)
	assert_gt((kick["vel"] as Vector2).length(), 0.0,
		"the direct goal kick did not clear the ball")
	var steady := MatchRestartSheet.keeper_clear_point(
		taker.pos, {"kic": 100}, aim, _rng(404))
	assert_true(steady.distance_to(aim) > 0.0,
		"an accurate keeper did not aim the clearance")


func test_a_goal_kick_finds_a_short_outlet_with_possession() -> void:
	var taker := _player(1, 0, MatchPitchSheet.goal_kick_pos(1), 1, true)
	var mate := _player(2, 0, Vector2(17.5, W * 0.5), 5)
	var plan := MatchRestartSheet.goal_kick_plan([taker, mate], taker, 0, 1,
		{"possession": 0.9}, _rng(405))
	assert_eq(str(plan["action"]), "pass",
		"a possession goal kick did not use its short outlet")
	assert_eq(int((plan["mate"] as MatchPlayer).id), mate.id,
		"the goal kick picked the wrong outlet")
	assert_eq(plan["target"], mate.pos, "the goal kick aimed off the outlet")
	var far := _player(3, 0, Vector2(90.0, W * 0.5), 7)
	var fallback := MatchRestartSheet.goal_kick_plan([taker, far], taker, 0, 1,
		{"possession": 0.9}, _rng(405))
	assert_eq(str(fallback["action"]), "clear",
		"a possession goal kick with no outlet did not clear long")


func test_a_short_corner_reaches_a_nearby_runner() -> void:
	var flag := Vector2(L, 0.0)
	var taker := _player(1, 0, Vector2(L - 0.5, 0.5), 7)
	var runner := _player(2, 0, Vector2(L - 5.0, 2.0), 9)
	var plan := MatchRestartSheet.corner_plan([taker, runner], taker, 0, 1, flag,
		"short", _rng(406))
	assert_eq(str(plan["kind"]), "pass",
		"a short corner with a nearby runner did not pass short")
	assert_eq(str(plan["routine"]), "short",
		"the short corner lost its routine")
	assert_eq(int((plan["mate"] as MatchPlayer).id), runner.id,
		"the short corner picked the wrong runner")
	assert_true(bool(plan["counts_cross"]),
		"the short corner did not count its cross")


func test_a_far_post_corner_crosses_and_counts() -> void:
	var flag := Vector2(L, 0.0)
	var taker := _player(1, 0, Vector2(L - 0.5, 0.5), 7)
	var far := _player(2, 0, Vector2(L - 30.0, 30.0), 9)
	var plan := MatchRestartSheet.corner_plan([taker, far], taker, 0, 1, flag,
		"far_post", _rng(407))
	assert_eq(str(plan["kind"]), "cross",
		"the far-post corner did not cross")
	assert_eq(str(plan["routine"]), "far_post",
		"the far-post corner lost its routine")
	assert_true(bool(plan["counts_cross"]), "the cross was not counted")
	assert_true(bool(plan["lofted"]), "the corner cross was not lofted")
	var short_fallback := MatchRestartSheet.corner_plan([taker, far], taker, 0, 1,
		flag, "short", _rng(407))
	assert_eq(str(short_fallback["kind"]), "cross",
		"a short corner with no nearby runner did not fall back to a cross")
	assert_eq(str(short_fallback["routine"]), "far_post",
		"the short fallback lost its routine")


func test_a_penalty_is_taken_and_announced() -> void:
	var plan := MatchRestartSheet.penalty_plan(_rng(408))
	assert_eq(str(plan["kind"]), "penalty", "the penalty lost its kick kind")
	assert_true(str(plan["event"]) == "penalty_taken",
		"the penalty was not announced")
	assert_almost_eq(float(plan["power"]), 0.92, 0.001, "the penalty power drifted")
	assert_gt(absf(float(plan["aim_y"])), 1.6, "the penalty aimed at the keeper")
	assert_lt(absf(float(plan["aim_y"])), 3.3, "the penalty aimed wide")
	assert_gt(float(plan["aim_z"]), 0.3, "the penalty stayed on the floor")
	assert_lt(float(plan["aim_z"]), 1.5, "the penalty sailed over the bar")


func test_restart_takers_prefer_the_goal_kick_keeper_and_sharpshooter() -> void:
	var gk := _player(1, 0, Vector2(5.0, W * 0.5), 1, true)
	var near := _player(2, 0, Vector2(40.0, W * 0.5), 6)
	var far := _player(3, 0, Vector2(60.0, W * 0.5), 9, false, 95, 90)
	var players: Array = [gk, near, far]
	var goal_kick := MatchRestartSheet.find_taker("goal_kick", 0, near.pos,
		players, 0.0, {})
	assert_eq(int(goal_kick.id), gk.id, "the goal kick did not use the keeper")
	var penalty := MatchRestartSheet.find_taker("penalty", 0, near.pos,
		players, 0.0, {})
	assert_eq(int(penalty.id), far.id,
		"the penalty did not pick the sharpest taker")
	var nearest := MatchRestartSheet.find_taker("throw_in", 0, near.pos,
		players, 0.0, {})
	assert_eq(int(nearest.id), near.id, "the throw-in did not pick the nearest")
	var locked := MatchRestartSheet.find_taker("throw_in", 0, near.pos,
		players, 10.0, {2: 40.0})
	assert_eq(int(locked.id), far.id,
		"a locked-out nearest player was not skipped")
	var all_locked := MatchRestartSheet.find_taker("throw_in", 0, near.pos,
		players, 10.0, {2: 40.0, 3: 40.0})
	assert_eq(int(all_locked.id), near.id,
		"an all-locked restart lost its nearest fallback")


func test_penalty_arrangement_places_the_keepers_and_blocks() -> void:
	var spot := Vector2(L - 11.0, W * 0.5)
	var taker := _player(1, 0, spot, 9)
	var own_gk := _player(2, 0, Vector2(95.0, W * 0.5), 1, true)
	var opp_gk := _player(3, 1, Vector2(5.0, W * 0.5), 1, true)
	var outfield := _player(4, 1, Vector2(60.0, W * 0.5), 4)
	var off := _player(5, 0, Vector2(50.0, W * 0.5), 8)
	off.sent_off = true
	MatchRestartSheet.arrange_penalty(
		[taker, own_gk, opp_gk, outfield, off], 0, taker, spot, 1, L, W, _rng(409))
	assert_eq(taker.pos, spot, "the penalty taker left the spot")
	assert_almost_eq(own_gk.pos.x, L - 0.5, 0.001,
		"the attacking keeper did not stand on the line")
	assert_almost_eq(own_gk.pos.y, W * 0.5, 0.001,
		"the attacking keeper did not stand in the middle")
	assert_eq(opp_gk.pos, Vector2(5.0, W * 0.5),
		"the defending keeper moved during the penalty")
	assert_lt(outfield.pos.x, spot.x - 4.5,
		"the defender did not step behind the penalty spot")
	assert_gt(outfield.pos.y, 3.0, "the defender left the field")
	assert_lt(outfield.pos.y, W - 3.0, "the defender left the field")
	assert_eq(off.pos, Vector2(50.0, W * 0.5),
		"a sent-off player moved during the penalty")


func test_free_kicks_pick_a_shot_a_cross_or_a_short_pass() -> void:
	var taker := _player(1, 0, Vector2(L - 20.0, W * 0.5), 9)
	var mate := _player(2, 0, Vector2(L - 14.0, W * 0.5), 8)
	var shot_seed := -1
	for seed_in in range(40):
		var plan := MatchRestartSheet.free_kick_plan([taker, mate], taker, 0, 1,
			false, true, _rng(seed_in))
		if str(plan["kind"]) == "shoot":
			shot_seed = seed_in
			assert_eq(str(plan["routine"]), "direct",
				"the direct free kick lost its routine")
			assert_gt(absf(float(plan["aim_y"])), 0.0,
				"the free kick did not pick an aim")
			break
	assert_gt(shot_seed, -1, "a direct free kick never tried a shot")
	var indirect := MatchRestartSheet.free_kick_plan([taker, mate], taker, 0, 1,
		true, true, _rng(1))
	assert_eq(str(indirect["kind"]), "pass",
		"an indirect free kick tried to shoot")
	assert_eq(int((indirect["mate"] as MatchPlayer).id), mate.id,
		"the free kick picked the wrong outlet")
	var target: Vector2 = indirect["target"]
	assert_almost_eq(target.x, mate.pos.x + 3.0, 0.001,
		"the short free kick was not led forward")
	var flank := _player(3, 0, Vector2(L - 35.0, 8.0), 7)
	var cross := MatchRestartSheet.free_kick_plan([flank, mate], flank, 0, 1,
		false, false, _rng(1))
	assert_eq(str(cross["kind"]), "cross",
		"a wide free kick did not cross")
	assert_eq(str(cross["routine"]), "worked",
		"a worked free kick lost its routine")
	var lone := MatchRestartSheet.free_kick_plan([taker], taker, 0, 1,
		true, false, _rng(1))
	assert_eq(str(lone["kind"]), "pass",
		"a short free kick with no mate did not keep the ball")
	assert_eq(lone["mate"], null, "a short free kick found a phantom mate")


func test_corner_aim_reads_the_routine_and_flag() -> void:
	assert_almost_eq(MatchRestartSheet.corner_aim("short", Vector2(L, 0.0), W),
		W * 0.5, 0.001, "the short corner did not aim at the near post")
	assert_gt(MatchRestartSheet.corner_aim("far_post", Vector2(L, 0.0), W),
		W * 0.5, "the top flag swept to the far post")
	assert_lt(MatchRestartSheet.corner_aim("far_post", Vector2(L, W), W),
		W * 0.5, "the bottom flag swept to the far post")
	assert_lt(MatchRestartSheet.corner_aim("near_post", Vector2(L, 0.0), W),
		W * 0.5, "the top flag did not aim at the near post")
