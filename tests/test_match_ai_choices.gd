extends GdToolsTest


func _scene(seed_in: int) -> MatchEngine:
	var eng := MatchEngine.new(seed_in)
	eng.phase = "play"
	eng.possession_team = 0
	eng.ball.pos = Vector2(eng.L * 0.5, eng.W * 0.5)
	eng.ball.owner_id = -1
	eng.ball.vel = Vector2.ZERO
	return eng


func _outfield(eng, t: int):
	for p in eng.players:
		if p.team == t and not p.is_gk and not p.sent_off:
			return p
	return null


func _clear_opponents(eng, team: int, keep := -1) -> void:


	for q in eng.players:
		if q.team == team or q.id == keep:
			continue
		q.pos = Vector2(eng.L - 2.0, 2.0 + float(q.id % 60))


func test_reset_state_forgets_chains_and_cooldowns() -> void:
	var eng := _scene(61)
	var plan = eng.brain.on_ball
	plan.passes.chain_team = 0
	plan.passes.pass_chain[0] = [1, 2]
	plan.decide_cd[7] = 99.0
	plan.shots.last_shot[0] = 40.0
	plan.reset_state()
	assert_eq(plan.passes.chain_team, -1, "the pass chain team survived a reset")
	assert_eq(plan.passes.pass_chain[0].size(), 0, "the pass chain survived a reset")
	assert_true(plan.decide_cd.is_empty(), "the decision cooldowns survived a reset")
	assert_almost_eq(plan.shots.last_shot[0], -10.0, 0.01, "the shot timer survived a reset")


func test_pressure_planner_overrides_only_the_pass_margin() -> void:
	var eng := _scene(71)
	var base_plan := MatchAIPlanning.new(eng.brain)
	var pressure_plan := MatchPressurePlanning.new(eng.brain)
	assert_almost_eq(base_plan._pass_margin(1.5, false, "pass"),
		MatchAIPlanning.PASS_DRIBBLE_MARGIN, 0.0001,
		"the base planner lost its open-pass dribble margin")
	assert_almost_eq(pressure_plan._pass_margin(1.5, false, "pass"),
		MatchAIPlanning.PASS_PRESSURE_MARGIN, 0.0001,
		"the pressure planner did not override the open-pass margin")
	assert_almost_eq(pressure_plan._pass_margin(0.5, false, "pass"),
		MatchAIPlanning.PASS_SINGLE_MARGIN, 0.0001,
		"the pressure planner lost its single-marker release margin")
	assert_almost_eq(base_plan._pass_margin(1.5, true, "pass"),
		MatchAIPlanning.PASS_FINAL_THIRD_MARGIN, 0.0001,
		"the base planner lost its final-third margin")
	assert_almost_eq(pressure_plan._pass_margin(1.5, true, "pass"),
		MatchAIPlanning.PASS_FINAL_THIRD_MARGIN, 0.0001,
		"the pressure planner lost its final-third margin")


func test_a_keeper_in_possession_distributes() -> void:
	var eng := _scene(62)
	var gk = eng._gk_of(0)
	assert_not_null(gk, "the fixture has no home keeper")
	eng.ball.owner_id = gk.id
	eng.ball.pos = gk.pos
	eng.brain.on_ball.update(0.016)
	assert_gt(gk.action_t, 0.0, "the keeper did not start a distribution")


	assert_ne(eng.ball.owner_id, gk.id, "the keeper kept the ball after distributing")
	assert_gt(gk.action_t, 0.4, "the keeper finished the distribution beat early")

	var t: float = gk.action_t
	eng.brain.on_ball.update(0.016)
	assert_almost_eq(gk.action_t, t, 0.001, "the keeper distributed twice in the same beat")


func test_a_pressed_keeper_in_the_six_yard_box_clears() -> void:
	var eng := _scene(66)
	var gk = eng._gk_of(0)
	assert_not_null(gk, "the fixture has no keeper")
	gk.pos = eng.own_goal_pos(0) + Vector2(4.0, 0.0)
	gk.target = gk.pos
	var opp = _outfield(eng, 1)
	assert_not_null(opp, "the fixture has no away outfielder")
	opp.pos = gk.pos + Vector2(0.4, 0.0)
	eng.ball.owner_id = gk.id
	eng.ball.pos = gk.pos
	gk.hand_since = -1.0
	gk.action_t = 0.0
	eng.brain.on_ball.reset_state()
	eng.brain.on_ball._gk_distribute(gk)
	assert_eq(eng.ball.owner_id, -1, "the keeper kept the ball at his feet in the six-yard box")
	assert_eq(gk.state, "clear", "the pressed keeper did not clear from his six-yard box")


func test_the_carrier_decides_on_a_cooldown() -> void:
	var eng := _scene(63)
	_clear_opponents(eng, 0)
	var p = _outfield(eng, 0)
	eng.ball.owner_id = p.id
	eng.ball.pos = p.pos
	p.pos = Vector2(eng.L * 0.5, eng.W * 0.5)
	p.action_t = 0.0
	eng.brain.on_ball.update(0.016)
	var cd: float = eng.brain.on_ball.decide_cd.get(p.id, 0.0)
	assert_gt(cd, eng.clock, "the first decision did not arm a cooldown")
	eng.brain.on_ball.update(0.016)
	assert_almost_eq(eng.brain.on_ball.decide_cd[p.id], cd, 0.01, "the carrier decided again inside its cooldown")


func _striker(eng):
	for q in eng.players:
		if q.team == 0 and q.role == "ST":
			return q
	return _outfield(eng, 0)


func test_a_carrier_in_the_box_shoots() -> void:
	var eng := _scene(64)
	_clear_opponents(eng, 0)
	var p = _striker(eng)
	p.pos = eng.to_world(0, Vector2(0.90, 0.5))
	p.facing = Vector2(1, 0)
	p.attr["sho"] = 95.0
	p.cooldown = 0.0
	eng.ball.pos = p.pos
	eng.ball.owner_id = p.id
	eng.ball.vel = Vector2.ZERO
	eng.brain.on_ball.reset_state()


	var shot_at := -1.0
	for i in range(240):
		eng.clock += 1.0 / 60.0
		p.action_t = 0.0
		p.cooldown = 0.0
		eng.brain.on_ball.decide(p)
		if eng.brain.on_ball.shots.last_shot[0] > -1.0:
			shot_at = eng.brain.on_ball.shots.last_shot[0]
			break
	assert_gt(shot_at, -1.0, "a striker alone in the box never shot")
	assert_ne(eng.ball.owner_id, p.id, "the striker still owned the ball after shooting")


func test_a_wide_carrier_crosses_or_passes_into_the_box() -> void:
	var eng := _scene(65)
	_clear_opponents(eng, 0)
	var p = _outfield(eng, 0)
	p.pos = eng.to_world(0, Vector2(0.75, 0.12))
	p.attr["dri"] = 1.0
	p.attr["sho"] = 1.0
	var mate = null
	for q in eng.players:
		if q.team == 0 and q.id != p.id and not q.is_gk:
			mate = q
			break
	mate.pos = eng.to_world(0, Vector2(0.92, 0.5))
	eng.ball.pos = p.pos
	eng.ball.owner_id = p.id
	eng.ball.vel = Vector2.ZERO
	eng.brain.on_ball.reset_state()
	eng.brain.on_ball.decide(p)
	assert_ne(eng.ball.owner_id, p.id, "a wide carrier kept the ball instead of playing it in")


func test_the_crossing_lever_moves_the_choice_to_cross() -> void:


	var low: float = MatchAIPasses.cross_pull({"crossing": 0.0})
	var mid: float = MatchAIPasses.cross_pull({"crossing": 0.5})
	var high: float = MatchAIPasses.cross_pull({"crossing": 1.0})
	assert_lt(low, mid, "a side told not to cross still valued the cross as much")
	assert_gt(high, mid, "a side told to cross did not value the cross more")
	assert_gt(high - low, 0.90,
		"the crossing lever's whole range barely moves the cross (%0.2f)" % (high - low))


	var weakest: float = MatchAIPasses.cross_pull({"crossing": 0.48})
	var strongest: float = MatchAIPasses.cross_pull({"crossing": 0.60})
	assert_gt(strongest - weakest, 0.15,
		"the shipped clubs' own crossing spread is worth nothing (%0.2f)" % (strongest - weakest))


func test_the_default_crossing_level_keeps_the_old_pull() -> void:
	assert_almost_eq(MatchAIPasses.cross_pull({"crossing": 0.5}), 0.28, 0.0001,
		"the default crossing level no longer reproduces the shipped cross pull")


	assert_almost_eq(MatchAIPasses.cross_pull({}), 0.28, 0.0001,
		"a style without a crossing lever did not fall back to the default")


func test_a_wide_carrier_still_plays_the_ball_in_at_a_low_lever() -> void:
	var eng := _scene(652)
	_clear_opponents(eng, 0)
	var p = _outfield(eng, 0)
	p.pos = eng.to_world(0, Vector2(0.75, 0.12))
	var mate = null
	for q in eng.players:
		if q.team == 0 and q.id != p.id and not q.is_gk:
			mate = q
			break
	mate.pos = eng.to_world(0, Vector2(0.92, 0.5))
	eng.ball.pos = p.pos
	eng.ball.owner_id = p.id
	eng.ball.vel = Vector2.ZERO
	var style: Dictionary = eng.style_of(0).duplicate()
	style["crossing"] = 0.0
	eng.live_style[0] = style
	eng.brain.on_ball.reset_state()
	var choice: Dictionary = eng.brain.on_ball.passes.best_pass(p, style)
	assert_false((choice["mate"] as Object) == null, "a low lever stranded the wide carrier")


func test_a_crowded_own_box_clears() -> void:
	var eng := _scene(66)
	var p = _outfield(eng, 0)
	p.role = "CD"
	p.pos = eng.to_world(0, Vector2(0.08, 0.5))
	for q in eng.players:
		if q.team == 1 and not q.is_gk:
			q.pos = p.pos + Vector2(1.2, 0.4 * float(q.id % 3))
	eng.ball.pos = p.pos
	eng.ball.owner_id = p.id
	eng.ball.vel = Vector2.ZERO
	eng.brain.on_ball.reset_state()
	eng.brain.on_ball.decide(p)
	assert_ne(p.state, "dribble", "a defender surrounded in his own box dribbled")


func test_the_urgency_rises_while_the_ball_is_stuck() -> void:
	var eng := _scene(67)
	eng.ball.pos = Vector2(eng.L * 0.5, eng.W * 0.5)
	var plan = eng.brain.on_ball
	plan.reset_state()
	assert_almost_eq(plan._urgency(0), 0.0, 0.001, "a fresh clock claims urgency")
	assert_almost_eq(plan._urgency(0), 0.0, 0.001, "the first look should only record the band")
	eng.clock += 20.0
	assert_gt(plan._urgency(0), 0.5, "a ball stuck in one band never grew urgent")
	eng.ball.pos = eng.to_world(0, Vector2(0.95, 0.5))
	assert_almost_eq(plan._urgency(0), 0.0, 0.001, "progress did not clear the urgency")


func test_dribble_steers_away_from_the_nearest_defender() -> void:
	var eng := _scene(68)
	var p = _outfield(eng, 0)
	p.pos = Vector2(eng.L * 0.5, eng.W * 0.5)
	var q = _outfield(eng, 1)
	q.pos = p.pos + Vector2(3.0, 0.0)
	eng.ball.pos = p.pos
	eng.ball.owner_id = p.id
	eng.brain.on_ball._dribble(p, eng.target_goal_pos(0), 0.0)
	assert_eq(p.state, "dribble", "the carrier did not enter a dribble")
	var dirv: Vector2 = (p.target - p.pos).normalized()
	assert_lt(dirv.angle_to(Vector2.RIGHT), 0.5, "the carrier dribbled straight into the defender")


func test_the_dribble_run_keeps_the_dispersion_scale() -> void:
	assert_almost_eq(MatchMovementParams.DRIBBLE_RUN_SCALE, 0.67, 0.001,
		"DRIBBLE_RUN_SCALE drifted off the 0.67 run that keeps goal dispersion in band")
	var eng := _scene(70)
	_clear_opponents(eng, 0)
	var p = _striker(eng)
	p.pos = Vector2(eng.L * 0.5, eng.W * 0.5)
	p.spd_max = 8.0
	eng.ball.pos = p.pos
	eng.ball.owner_id = p.id
	var plan = eng.brain.on_ball
	plan.intent = null
	plan.decide_cd[p.id] = eng.clock + 2.0
	plan._dribble(p, eng.target_goal_pos(0), 0.0)
	var expected: float = maxf(MatchMovementParams.DRIBBLE_RUN_MIN,
		8.0 * 2.0 * MatchMovementParams.DRIBBLE_RUN_SCALE)
	var dlen: float = p.pos.distance_to(p.target)
	assert_almost_eq(dlen, expected, 0.01,
		"the dribble target ran %.2f m, not the coupled %.2f m" % [dlen, expected])


func test_dribble_targets_stay_inside_the_playable_pitch() -> void:
	var eng := _scene(9411)
	_clear_opponents(eng, 0)
	var p = _outfield(eng, 0)
	var goal: Vector2 = eng.target_goal_pos(0)
	var inset: float = MatchMovementParams.DRIBBLE_TARGET_INSET
	var plan = eng.brain.on_ball
	plan.intent = null
	var spots: Array = [
		Vector2(eng.L - 0.4, 1.0),
		Vector2(eng.L * 0.5, 0.5),
		Vector2(eng.L * 0.5, eng.W - 0.5),
		Vector2(1.0, eng.W * 0.5),
		Vector2(eng.L - 2.0, eng.W - 2.0),
		Vector2(2.0, 2.0),
		Vector2(eng.L - 1.0, 2.0),
		Vector2(eng.L * 0.5, 0.35),
	]
	for spot in spots:
		p.pos = spot
		p.target = spot
		eng.ball.pos = spot
		eng.ball.owner_id = p.id
		plan.decide_cd[p.id] = eng.clock + 2.0
		plan._dribble(p, goal, 0.0)
		assert_between(p.target.x, inset, eng.L - inset,
			"a dribble target from %s left the pitch in x: %s" % [spot, p.target])
		assert_between(p.target.y, inset, eng.W - inset,
			"a dribble target from %s left the pitch in y: %s" % [spot, p.target])


func _shape_scene(seed_in: int) -> MatchEngine:
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.phase = "play"
	eng.possession_team = 0
	eng.ball.pos = Vector2(eng.L * 0.5, eng.W * 0.5)
	eng.ball.owner_id = -1
	eng.ball.vel = Vector2.ZERO
	return eng


func _keeper(eng: MatchEngine, team: int):
	for p in eng.players:
		if p.team == team and p.is_gk:
			return p
	return null


func _role(eng: MatchEngine, team: int, role: String):
	for p in eng.players:
		if p.team == team and p.role == role:
			return p
	return null


func _park_the_attack(eng: MatchEngine) -> void:
	for p in eng.players:
		if p.team == 1:
			p.pos = Vector2(eng.L * 0.9, eng.W * 0.5)


func test_the_keeper_comes_for_a_loose_ball_in_his_box() -> void:
	var eng := _shape_scene(61)
	var gk = _keeper(eng, 0)
	assert_not_null(gk, "the fixture has no keeper")
	_park_the_attack(eng)
	var own: Vector2 = eng.own_goal_pos(0)
	eng.ball.pos = own + Vector2(6.0, 0.0)
	eng.brain._update_shapes()
	assert_eq(gk.state, "gk", "the keeper left his post for a ball six metres out")
	assert_almost_eq(gk.target.x, eng.ball.pos.x, 0.001,
		"the keeper did not come off his line for a loose ball")
	assert_almost_eq(gk.target.y, eng.ball.pos.y, 0.001,
		"the keeper did not shift across to a loose ball")


func test_the_keeper_dives_at_a_shot_heading_for_his_goal() -> void:
	var eng := _shape_scene(62)
	var gk = _keeper(eng, 0)
	assert_not_null(gk, "the fixture has no keeper")
	_park_the_attack(eng)
	var own: Vector2 = eng.own_goal_pos(0)
	gk.pos = own + Vector2(0.6 * float(eng.attacking_dir(0)), 0.0)
	eng.ball.pos = own + Vector2(20.0, 0.0)
	eng.ball.vel = Vector2(-20.0, 0.0)
	eng.brain._update_shapes()
	assert_eq(gk.state, "gk_dive", "the keeper stood still as a shot came in")
	assert_almost_eq(gk.target.x, own.x + 0.55, 0.001,
		"the dive did not reach across his goal line")


func test_the_keeper_dives_across_his_goal_line_after_the_teams_swap_ends() -> void:
	var eng := _shape_scene(62)
	for t in range(2):
		eng.teams[t]["dir"] *= -1
	var gk = _keeper(eng, 0)
	assert_not_null(gk, "the fixture has no keeper")
	_park_the_attack(eng)
	var own: Vector2 = eng.own_goal_pos(0)
	var attack_dir: int = eng.attacking_dir(0)
	gk.pos = own + Vector2(0.6 * float(attack_dir), 0.0)
	eng.ball.pos = own + Vector2(20.0 * float(attack_dir), 0.0)
	eng.ball.vel = Vector2(20.0 * -float(attack_dir), 0.0)
	eng.brain._update_shapes()
	assert_eq(gk.state, "gk_dive", "the keeper stood still after the ends swapped")
	assert_almost_eq(gk.target.x, own.x + 0.55 * float(attack_dir), 0.001,
		"the dive reached the wrong side of the goal line after the ends swapped")


func test_the_keeper_holds_his_line_until_his_reaction_expires() -> void:
	var eng := _shape_scene(64)
	var gk = _keeper(eng, 0)
	assert_not_null(gk, "the fixture has no keeper")
	_park_the_attack(eng)
	var own: Vector2 = eng.own_goal_pos(0)
	eng.ball.pos = own + Vector2(20.0, 0.0)
	eng.ball.vel = Vector2(-20.0, 0.0)
	eng.brain.gk_react_at[0] = eng.clock + 5.0
	eng.brain._update_shapes()
	assert_ne(gk.state, "gk_dive", "the keeper dived before his reaction time")
	assert_almost_eq(gk.target.y, own.y, 4.5, "the keeper left his goal while still reading the shot")


func test_the_shape_sends_closest_man_to_press_a_loose_ball() -> void:
	var eng := _shape_scene(63)
	var hunter = _role(eng, 1, "ST")
	assert_not_null(hunter, "the fixture has no away striker")
	var station: Vector2 = eng.to_world(1, hunter.base)
	eng.ball.pos = station + Vector2(4.0, 0.0)
	for p in eng.players:
		if p.is_gk:
			continue
		p.pos = eng.to_world(p.team, p.base)
	eng.brain._update_shapes()
	assert_eq(hunter.state, "press", "the nearest station did not close a loose ball")
	assert_lte(hunter.target.distance_to(eng.ball.pos), 1.5, "the presser ran away from the ball")


func test_a_body_outside_the_press_travel_does_not_chase() -> void:
	var eng := _shape_scene(65)
	var hunter = _role(eng, 1, "ST")
	assert_not_null(hunter, "the fixture has no away striker")
	for p in eng.players:
		if p.is_gk:
			continue
		p.pos = eng.to_world(p.team, p.base)
	var far: Vector2 = eng.to_world(1, Vector2(0.15, 0.5))
	eng.ball.pos = far
	eng.brain._update_shapes()
	assert_ne(hunter.state, "press",
		"a striker 40 m from his station chased a ball outside his travel")


func test_a_resting_ball_outside_travel_pulls_the_nearest_body() -> void:
	var eng := _shape_scene(66)
	for p in eng.players:
		if p.is_gk:
			continue
		p.pos = eng.to_world(p.team, p.base)
	eng.ball.pos = eng.to_world(1, Vector2(0.15, 0.5))
	eng.ball.vel = Vector2.ZERO
	eng.ball.loose_t = 3.0
	eng.brain._update_shapes()
	var chasers := 0
	for p in eng.players:
		if p.is_gk or p.sent_off:
			continue
		if str(p.state) == "press" and p.target.distance_to(eng.ball.pos) < 2.0:
			chasers += 1
	assert_gt(chasers, 0, "a resting ball outside every press travel never drew a body")


func test_a_rangeless_chance_is_not_worth_a_shot() -> void:
	var eng := _scene(69)
	var plan = eng.brain.on_ball
	var p = _outfield(eng, 0)
	_clear_opponents(eng, 0)
	var even := MatchEngine.new(1, "ENG-MCI1", "ENG-MCI1")
	var ratio: float = even.expected_goals(even.target_goal_pos(0) + Vector2(-9.0, 0.0), 0.0, 0) \
		/ even.expected_goals(even.target_goal_pos(0) + Vector2(-23.0, 0.0), 0.0, 0)
	assert_gt(ratio, 4.0,
		"a 9 m chance is priced only %.1f times a 23 m one, so distance cannot drive the decision" % ratio)
	var near: float = plan.shots.score(float(p.attr["sho"]), 0.05, 0.0, 0.0)
	var far: float = plan.shots.score(float(p.attr["sho"]), 0.006, 0.0, 0.0)
	assert_gt(near - far, 0.20,
		"a 9 m chance outscores a 23 m one by only %.2f, so the score ignores the chance" % (near - far))
	assert_gt(near, MatchAIShots.SHOOT_THRESHOLD - 0.25,
		"a clear chance (%.2f) sits too far under the shoot threshold (%.2f)" % [near, MatchAIShots.SHOOT_THRESHOLD])


func test_a_close_clean_chance_takes_the_quick_finish() -> void:
	var eng := _scene(71)
	var p = _role(eng, 0, "ST")
	var goal: Vector2 = eng.target_goal_pos(0)
	p.pos = goal + Vector2(-10.0, 0.0)
	p.vel = Vector2.ZERO
	p.facing = (goal - p.pos).normalized()
	p.cooldown = 0.0
	for q in eng.players:
		if q.team == 1:
			q.pos = Vector2(2.0, 2.0 + float(q.id % 30))
			q.vel = Vector2.ZERO
	eng.ball.pos = p.pos
	eng.ball.owner_id = p.id
	var plan = eng.brain.on_ball
	var shots := 0
	for i in range(40):
		eng.rng.seed = 900 + i
		plan.shots.last_shot[0] = -10.0
		plan.decide_cd.clear()
		p.cooldown = 0.0
		var before: int = int(eng.stats[0]["shots"])
		plan.shots.try_shot(p, p.pos.distance_to(goal), eng.opponent_goal_angle(p), 0.0, true)
		if int(eng.stats[0]["shots"]) > before:
			shots += 1
	assert_gt(shots, 8,
		"a clean 10 m chance never took the quick finish in %d tries" % shots)


func test_final_third_supports_offer_at_the_box_edge() -> void:
	var eng := _shape_scene(72)
	var carrier = _role(eng, 0, "ST")
	var support = _role(eng, 0, "CAM")
	assert_not_null(support, "the fixture has no attacking midfielder")
	var goal: Vector2 = eng.target_goal_pos(0)
	for q in eng.players:
		if q.team == 1 and not q.is_gk:
			q.pos = goal + Vector2(-20.0, float((q.id % 40) - 20))
			q.vel = Vector2.ZERO
	carrier.pos = goal + Vector2(-9.0, 34.0)
	carrier.vel = Vector2.ZERO
	support.pos = goal + Vector2(-16.0, 30.0)
	support.vel = Vector2.ZERO
	eng.ball.owner_id = carrier.id
	eng.ball.pos = carrier.pos
	eng.brain._update_shapes()
	var final_third: float = eng.attacking_x(0, support.target)
	eng.ball.pos = Vector2(20.0, 34.0)
	eng.brain._update_shapes()
	var own_half: float = eng.attacking_x(0, support.target)
	assert_gt(final_third - own_half, 1.5,
		"the support did not climb toward the box edge for a final-third ball")


func test_a_live_runner_earns_the_feed_bonus() -> void:
	assert_almost_eq(MatchMovementParams.RUN_PASS_BONUS, 0.66, 0.001,
		"RUN_PASS_BONUS drifted off the 0.66 feed that restores run_to_pass")
	var eng := _shape_scene(74)
	_clear_opponents(eng, 0)
	var carrier = _role(eng, 0, "CAM")
	var runner = _role(eng, 0, "ST")
	assert_not_null(carrier, "the fixture has no CAM")
	assert_not_null(runner, "the fixture has no ST")
	carrier.pos = Vector2(eng.L * 0.55, eng.W * 0.5)
	carrier.vel = Vector2.ZERO
	runner.pos = Vector2(eng.L * 0.72, eng.W * 0.42)
	runner.vel = Vector2.ZERO
	runner.run_kind = "behind"
	runner.run_to = Vector2(eng.L * 0.86, eng.W * 0.42)
	runner.run_until = eng.clock + 4.0
	eng.ball.owner_id = carrier.id
	eng.ball.pos = carrier.pos
	eng.possession_team = 0
	var style := {"directness": 0.5, "crossing": 0.5, "tempo": 0.5}
	var with_run: Dictionary = eng.brain.on_ball.passes.best_pass(carrier, style)
	assert_not_null(with_run.get("mate"), "no pass mate with a live runner on")
	assert_eq(with_run["mate"].id, runner.id, "the live runner was not the pass target")
	assert_eq(str(with_run.get("kind", "")), "through",
		"a live runner did not earn a through feed")
	var lead: Variant = eng.brain.on_ball.passes.run_lead(runner, 0.4)
	assert_true(lead != null, "a live behind run produced no lead point")
	runner.run_kind = ""
	var without: Dictionary = eng.brain.on_ball.passes.best_pass(carrier, style)
	assert_gt(float(with_run.get("score", -99.0)) - float(without.get("score", -99.0)), 0.2,
		"clearing the run did not drop the pass score by the feed bonus")


func test_a_weak_finisher_pays_the_shot_score_penalty() -> void:
	var plan = _scene(80).brain.on_ball
	var weak: float = plan.shots.score(40.0, 0.05, 0.0, 0.0)
	var strong: float = plan.shots.score(60.0, 0.05, 0.0, 0.0)
	assert_lt(weak, strong, "the weak finisher did not pay the shot-score penalty")


func test_a_set_intent_holds_the_open_play_shot_off() -> void:
	var eng := _scene(81)
	var p = _striker(eng)
	var plan = eng.brain.on_ball
	plan.intent = plan
	assert_false(plan.shots.try_shot(p, 10.0, 0.5, 0.0, true),
		"a set intent still let a shot go")
	assert_false(plan.shots.try_long_shot(p, 22.0, 0.0, 0.2),
		"a set intent still let a long shot go")
	plan.intent = null


func _clear_lane_scene(seed_in: int, sho: float) -> Array:
	var eng := _scene(seed_in)
	var p = _striker(eng)
	eng.ball.pos = p.pos
	eng.ball.owner_id = p.id
	p.facing = Vector2(1, 0)
	p.cooldown = 0.0
	p.attr["sho"] = sho
	p.subs = {}
	for q in eng.players:
		if q.team == 1 and not q.is_gk:
			q.pos = Vector2(2.0, 2.0 + float(q.id % 60))
	eng.brain.on_ball.reset_state()
	return [eng, p, eng.brain.on_ball]


func test_a_mid_range_chance_below_the_threshold_declines() -> void:
	var scene: Array = _clear_lane_scene(82, 41.0)
	var eng: MatchEngine = scene[0]
	var p = scene[1]
	var plan = scene[2]
	var goal: Vector2 = eng.target_goal_pos(0)
	p.pos = goal + Vector2(-20.0, 0.0)
	assert_false(plan.shots.try_shot(p, 20.0, 0.5, 1.0, false),
		"a low-value mid-range chance still fired")


func test_a_final_third_chance_gets_the_confidence_bump() -> void:
	var scene: Array = _clear_lane_scene(83, 85.0)
	var eng: MatchEngine = scene[0]
	var p = scene[1]
	var plan = scene[2]
	var goal: Vector2 = eng.target_goal_pos(0)
	p.pos = goal + Vector2(-21.0, 0.0)
	var final_third := 0
	for i in range(400):
		eng.rng.seed = 4000 + i
		p.cooldown = 0.0
		plan.shots.last_shot[0] = -10.0
		if plan.shots.try_shot(p, 21.0, 0.5, 0.5, true):
			final_third += 1
	var open_play := 0
	for i in range(400):
		eng.rng.seed = 4000 + i
		p.cooldown = 0.0
		plan.shots.last_shot[0] = -10.0
		if plan.shots.try_shot(p, 21.0, 0.5, 0.5, false):
			open_play += 1
	assert_gt(final_third, 0, "a final-third chance never took the confidence bump")
	assert_eq(open_play, 0, "a chance without the bump still cleared the shoot threshold")


func test_a_rare_long_shot_fires_for_a_strong_finisher() -> void:
	var scene: Array = _clear_lane_scene(84, 90.0)
	var eng: MatchEngine = scene[0]
	var p = scene[1]
	var plan = scene[2]
	var before: int = int(eng.stats[0]["shots"])
	for i in range(3000):
		eng.rng.seed = 5000 + i
		p.cooldown = 0.0
		plan.shots.try_long_shot(p, 22.0, 0.0, 0.2)
	assert_gt(int(eng.stats[0]["shots"]) - before, 0,
		"a strong finisher never took the rare long shot in 3000 tries")


func test_a_long_pass_chain_forgets_its_oldest_link() -> void:
	var eng := _scene(85)
	var p = _outfield(eng, 0)
	var plan = eng.brain.on_ball
	plan.passes.reset()
	for i in range(4):
		plan.passes.remember(p)
	assert_eq(plan.passes.pass_chain[p.team].size(), 3, "the chain grew past three links")


func test_recycle_break_needs_a_known_chain_and_open_mate() -> void:
	var eng := _scene(86)
	var p = _striker(eng)
	eng.ball.pos = p.pos
	eng.ball.owner_id = p.id
	for q in eng.players:
		if q.team == 1 and not q.is_gk:
			q.pos = Vector2(2.0, 2.0 + float(q.id % 60))
	var mate = null
	for q in eng.players:
		if q.team == 0 and q.id != p.id and not q.is_gk:
			mate = q
			break
	mate.pos = p.pos + Vector2(8.0, 0.0)
	mate.vel = Vector2.ZERO
	var plan = eng.brain.on_ball
	plan.passes.reset()
	var style := {"directness": 0.5, "crossing": 0.5}
	assert_null(plan.passes.recycle_break(p, 1.5, style), "an empty chain recycled")
	plan.passes.chain_team = p.team
	plan.passes.pass_chain[p.team] = [p.id + 500, p.id + 501]
	assert_null(plan.passes.recycle_break(p, 1.5, style),
		"a chain without the carrier recycled")
	plan.passes.pass_chain[p.team] = [p.id + 500, p.id]
	assert_not_null(plan.passes.recycle_break(p, 1.5, style),
		"an open mate in a known chain had no break")


func test_run_lead_expires_with_the_run_and_respects_offside() -> void:
	var eng := _scene(87)
	var runner = _outfield(eng, 0)
	var plan = eng.brain.on_ball
	runner.run_kind = "behind"
	runner.run_to = Vector2(eng.L * 0.7, eng.W * 0.5)
	runner.run_until = -1.0
	assert_null(plan.passes.run_lead(runner, 0.4), "an expired run still led")
	runner.run_until = eng.clock + 4.0
	runner.pos = Vector2(eng.L - 5.0, eng.W * 0.5)
	runner.run_to = Vector2(eng.L + 20.0, eng.W * 0.5)
	assert_null(plan.passes.run_lead(runner, 0.4), "an offside lead was returned")


func _engine(seed_in: int) -> MatchEngine:
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.verbose = false
	eng.phase = "play"
	eng.ball.owner_id = -1
	eng.ball.vel = Vector2.ZERO
	eng.possession_team = 0
	return eng


func _by_role(eng: MatchEngine, t: int, role: String):
	for p in eng.players:
		if p.team == t and p.role == role:
			return p
	return null


func _setup_attack(eng: MatchEngine) -> Array:
	var carrier = _by_role(eng, 0, "CAM")
	carrier.pos = eng.to_world(0, Vector2(0.62, 0.5))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.possession_team = 0
	var rw = _by_role(eng, 0, "RW")
	var lw = _by_role(eng, 0, "LW")
	rw.pos = eng.to_world(0, Vector2(0.78, 0.82))
	lw.pos = eng.to_world(0, Vector2(0.78, 0.18))
	return [carrier, rw, lw]


func test_proactive_runs_commit_and_respect_the_budget() -> void:
	var eng := _engine(9201)
	_setup_attack(eng)
	eng.brain._update_shapes()
	var active := 0
	for p in eng.players:
		if p.team == 0 and str(p.run_kind) in MatchAIRuns.PROACTIVE and eng.clock < p.run_until:
			active += 1
	assert_gte(active, 1, "no proactive runner committed in the attacking half")
	assert_lte(active, MatchMovementParams.RUN_BUDGET,
		"%d runners exceeded the %d budget" % [active, MatchMovementParams.RUN_BUDGET])


func test_a_committed_run_is_onside() -> void:
	var eng := _engine(9202)
	_setup_attack(eng)
	eng.brain._update_shapes()
	for p in eng.players:
		if p.team == 0 and str(p.run_kind) in MatchAIRuns.PROACTIVE:
			var line: float = eng.brain.pq.offside_line(0)
			assert_lte(eng.attacking_x(0, p.run_to), line + 0.6,
				"a %s run committed past the offside line" % str(p.run_kind))


func test_a_run_cancels_on_turnover() -> void:
	var eng := _engine(9203)
	_setup_attack(eng)
	eng.brain._update_shapes()
	var runner = null
	for p in eng.players:
		if p.team == 0 and str(p.run_kind) in MatchAIRuns.PROACTIVE:
			runner = p
			break
	assert_not_null(runner, "no runner committed to cancel")
	eng.possession_team = 1
	var opponent = _by_role(eng, 1, "ST")
	eng.ball.owner_id = opponent.id
	eng.ball.pos = opponent.pos
	eng.brain.runs.advance()
	assert_eq(str(runner.run_kind), "", "a proactive run survived a turnover")


func test_a_run_cancels_when_it_expires() -> void:
	var eng := _engine(9204)
	_setup_attack(eng)
	eng.brain._update_shapes()
	var runner = null
	for p in eng.players:
		if p.team == 0 and str(p.run_kind) in MatchAIRuns.PROACTIVE:
			runner = p
			break
	assert_not_null(runner, "no runner committed to expire")
	eng.clock = runner.run_until + 0.01
	eng.brain.runs.advance()
	assert_eq(str(runner.run_kind), "", "an expired run was not cleared")


func test_a_cooldown_blocks_an_immediate_rerun() -> void:
	var eng := _engine(9205)
	_setup_attack(eng)
	eng.brain._update_shapes()
	var runner = null
	for p in eng.players:
		if p.team == 0 and str(p.run_kind) in MatchAIRuns.PROACTIVE:
			runner = p
			break
	assert_not_null(runner, "no runner committed")
	var until_before: float = runner.run_until
	eng.clock = runner.run_until + 0.01
	eng.brain.runs.advance()
	eng.brain._update_shapes()
	assert_gte(runner.run_cooldown, eng.clock - 2.0, "the cooldown was not set after a run")
	assert_true(runner.run_cooldown > eng.clock or str(runner.run_kind) == "",
		"the same body immediately reran inside its cooldown (run_until %.1f)" % until_before)


func test_rest_defenders_stay_behind_the_ball() -> void:
	var eng := _engine(9206)
	var carrier = _by_role(eng, 0, "CAM")
	carrier.pos = eng.to_world(0, Vector2(0.80, 0.5))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.possession_team = 0
	eng.brain._update_shapes()
	var ball_depth: float = eng.attacking_x(0, eng.ball.pos)
	for role in ["RCB", "LCB", "RDM", "LDM"]:
		var p = _by_role(eng, 0, role)
		assert_lte(eng.attacking_x(0, p.target), ball_depth - 1.0,
			"%s did not hold behind an attacking-third ball" % role)


func test_best_pass_feeds_an_active_runner() -> void:
	var eng := _engine(9207)
	var pair := _setup_attack(eng)
	var carrier = pair[0]
	var rw = pair[1]
	rw.run_kind = "behind"
	rw.run_to = rw.pos + Vector2(8.0, 0.0)
	rw.run_until = eng.clock + 2.0
	var lead: Variant = eng.brain.on_ball.passes.run_lead(rw, 0.4)
	assert_not_null(lead, "an active behind run found no lead pass")
	var point: Vector2 = lead
	assert_gt(eng.attacking_x(0, point), eng.attacking_x(0, rw.pos) - 0.5,
		"the lead pass did not aim into the runner's path")
	assert_lte(eng.attacking_x(0, point), eng.brain.pq.offside_line(0) + 0.6,
		"the lead pass to a runner was offside")


func test_pass_reception_is_not_a_proactive_run() -> void:
	var eng := _engine(9208)
	var pair := _setup_attack(eng)
	var carrier = pair[0]
	var st = _by_role(eng, 0, "ST")
	eng.pass_ball(carrier, st.pos, false, st, "pass")
	assert_eq(str(st.run_kind), "receive",
		"a pass reception was not marked receive")
	assert_null(eng.brain.on_ball.passes.run_lead(st, 0.4),
		"a pass reception was treated as a proactive run")


func test_runs_commit_from_twenty_metres_out() -> void:
	var eng := _engine(9209)
	var carrier = _by_role(eng, 0, "CAM")
	carrier.pos = eng.to_world(0, Vector2(20.0 / eng.L + 0.02, 0.5))
	var rw = _by_role(eng, 0, "RW")
	rw.pos = eng.to_world(0, Vector2(0.42, 0.8))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.possession_team = 0
	for p in eng.players:
		if p.team == 0 and not p.is_gk and p.id != carrier.id:
			p.run_kind = ""
			p.run_cooldown = 0.0
	eng.brain.runs.commit_at[0] = -1.0e9
	eng.brain._update_shapes()
	var active := 0
	for p in eng.players:
		if p.team == 0 and str(p.run_kind) in MatchAIRuns.PROACTIVE and eng.clock < p.run_until:
			active += 1
	assert_gte(active, 1, "no run committed once the ball passed twenty metres")


func test_a_skilled_escape_keeps_the_ball_more_than_a_weak_one() -> void:
	var eng := _engine(9210)
	var plan = eng.brain.on_ball
	var skilled = eng.outfield_of(0)[0]
	var weak = eng.outfield_of(0)[1]
	skilled.attr["dri"] = 95
	skilled.attr["pac"] = 90
	skilled.attr["phy"] = 80
	weak.attr["dri"] = 25
	weak.attr["pac"] = 30
	weak.attr["phy"] = 35
	assert_gt(Attrs.escape_skill(skilled), Attrs.escape_skill(weak),
		"escape skill did not separate a silky carrier from a clumsy one")
	assert_gt(Attrs.dribble_decision(skilled), Attrs.dribble_decision(weak),
		"dribble decision did not separate the two carriers")
	var pressure := 1.4
	var strong: float = plan._dribble_score(skilled, 20.0, pressure, plan.e.style_of(0), false)
	var poor: float = plan._dribble_score(weak, 20.0, pressure, plan.e.style_of(0), false)
	assert_gt(strong, poor,
		"under pressure the skilled carrier did not score a higher dribble")


func test_a_keeper_carrying_the_ball_is_kept_inside_the_pitch() -> void:
	var eng := MatchEngine.new(9311, "ENG-MCI1", "ENG-IPS1")
	eng.phase = "play"
	var gk = eng._gk_of(0)
	var own: Vector2 = eng.own_goal_pos(0)
	var dir: int = eng.attacking_dir(0)
	gk.pos = Vector2(own.x + 0.9 * float(dir), eng.W * 0.5)
	gk.facing = Vector2(-float(dir), 0.0)
	eng.ball.owner_id = gk.id
	eng.ball.pos = gk.pos
	eng.ball.vel = Vector2.ZERO
	eng.ball.z = 0.0
	eng.ball.vz = 0.0
	for i in range(8):
		eng._ball_physics(1.0 / 60.0)
		assert_between(eng.ball.pos.x, 0.45, eng.L - 0.45,
			"a keeper's ball left the pitch")
	assert_gte((eng.ball.pos.x - gk.pos.x) * float(dir), 0.5,
		"a keeper retreating toward his goal dragged the ball toward the line")
