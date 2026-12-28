extends GdToolsTest


const SEEDS := 48
const COAST_SEEDS := 40
const PLANTS := "data/match_phase_plants.json"
const REGISTRY := "data/match_phase_constraints.json"


func before_all() -> void:
	MatchPhaseConstraints.assert_on_breach = false
	MatchPhaseConstraints.enabled = true
	MatchPhaseConstraints.clear()
	FoulConstraints.assert_on_breach = false
	HandballConstraints.assert_on_breach = false
	AddedTimeConstraints.assert_on_breach = false
	AttrLiveConstraints.assert_on_breach = false
	MatchMovementConstraints.assert_on_breach = false
	MatchShapeConstraints.assert_on_breach = false
	MatchKeeperChecks.assert_on_breach = false
	MatchKeeperChecks.enabled = false
	FoulConstraints.clear()
	HandballConstraints.clear()
	AddedTimeConstraints.clear()
	AttrLiveConstraints.clear()
	MatchMovementConstraints.clear()
	MatchShapeConstraints.clear()
	MatchKeeperChecks.clear()


func after_all() -> void:
	MatchPhaseConstraints.enabled = false
	MatchPhaseConstraints.assert_on_breach = false
	MatchPhaseConstraints.clear()
	MatchPhaseOffside.clear()


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _engine(seed: int) -> MatchEngine:
	MatchPhaseConstraints.clear()
	MatchPhaseConstraints.enabled = true
	return MatchEngine.new(seed)


func _breached() -> bool:
	return MatchPhaseConstraints.breaches().size() > 0


func _breach_ids() -> Array:
	var out: Array = []
	for item in MatchPhaseConstraints.breaches():
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func test_the_registry_reads_forty_predicates() -> void:
	var counts := MatchPhaseConstraints.registry_counts()
	assert_eq(int(counts["total"]), 40, "the registry should hold forty predicates")
	assert_eq(int(counts["checked"]), 40, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(MatchPhaseConstraints.checked_ids().size(), 40, "forty predicates run at the oracle")


func test_the_engine_commits_stay_clean() -> void:
	var eng := _engine(7001)
	assert_eq(eng.phase, "restart", "the match did not start at a kickoff")
	assert_false(_breached(), "the kickoff reported %s" % JSON.stringify(_breach_ids()))
	eng.ball.last_touch_team = 0
	eng._start_restart("throw_in", 1, Vector2(30.0, 0.0))
	assert_false(_breached(), "the restart reported %s" % JSON.stringify(_breach_ids()))
	eng._execute_restart()
	assert_eq(eng.phase, "play", "the restart did not return to play")
	assert_false(_breached(), "the executed restart reported %s" % JSON.stringify(_breach_ids()))
	eng._score_goal(0)
	assert_eq(eng.phase, "goal", "a goal did not stop the play")
	assert_false(_breached(), "the goal reported %s" % JSON.stringify(_breach_ids()))
	eng.setup_kickoff(0, false)
	assert_false(_breached(), "the goal kickoff reported %s" % JSON.stringify(_breach_ids()))
	eng.half = 1
	eng.phase = "play"
	eng.clock = 9999.0
	eng.added[0] = 0.0
	eng.tick()
	assert_eq(eng.phase, "half_time", "the first half did not stop at half-time")
	assert_false(_breached(), "half-time reported %s" % JSON.stringify(_breach_ids()))
	eng.begin_second_half()
	assert_eq(eng.half, 2, "the second half did not begin")
	assert_false(_breached(), "the second half reported %s" % JSON.stringify(_breach_ids()))
	eng.phase = "play"
	eng.clock = 99999.0
	eng.added[1] = 0.0
	eng.tick()
	assert_eq(eng.phase, "full_time", "the second half did not reach full time")
	assert_false(_breached(), "full time reported %s" % JSON.stringify(_breach_ids()))


func test_the_shootout_commits_stay_clean() -> void:
	var eng := _engine(7002)
	eng.requires_winner = true
	eng.score = [0, 0]
	eng.teams[0]["score"] = 0
	eng.teams[1]["score"] = 0
	eng.half = 2
	eng.phase = "play"
	eng.clock = 99999.0
	eng.added[1] = 0.0
	eng.tick()
	assert_eq(eng.phase, "et_break", "a level tie did not stop for extra time")
	assert_false(_breached(), "the extra-time break reported %s" % JSON.stringify(_breach_ids()))
	eng.resume_after_break()
	assert_eq(eng.half, 3, "extra time did not start")
	assert_false(_breached(), "extra time reported %s" % JSON.stringify(_breach_ids()))
	eng.half = 4
	eng.phase = "play"
	eng.clock = 99999.0
	eng.added[3] = 0.0
	eng.tick()
	assert_eq(eng.phase, "shootout", "a level extra time did not reach penalties")
	assert_false(_breached(), "the shootout reported %s" % JSON.stringify(_breach_ids()))
	var guard := 0
	while eng.phase != "full_time" and guard < 60000:
		eng.tick()
		guard += 1
	assert_eq(eng.phase, "full_time", "the shootout never finished")
	assert_false(_breached(), "the shootout full time reported %s" % JSON.stringify(_breach_ids()))


func test_an_illegal_transition_trips_the_first_fact() -> void:
	var eng := _engine(7101)
	eng.phase_audit = {"phase": "full_time", "half": 4, "home": 0, "away": 0,
		"goal_conceded_by": -1, "sent_off": []}
	eng.phase = "play"
	var report := MatchPhaseConstraints.audit("tick", eng)
	assert_true(_ids(report).has(MatchPhaseConstraints.ID_TRANSITION),
		"a full_time to play transition was not caught")


func test_a_kickoff_for_the_wrong_side_trips_the_goal_fact() -> void:
	var eng := _engine(7102)
	eng.phase = "goal"
	eng.phase_audit = {"phase": "goal", "half": 1, "home": 0, "away": 0,
		"goal_conceded_by": 0, "sent_off": []}
	eng.setup_kickoff(1, false)
	assert_true(_breach_ids().has(MatchPhaseConstraints.ID_GOAL),
		"a kickoff for the wrong side was not caught")


func test_extra_time_without_a_winner_trips_the_gate_fact() -> void:
	var eng := _engine(7103)
	eng.requires_winner = false
	eng.half = 3
	eng.phase = "et_break"
	eng.phase_audit = {"phase": "et_break", "half": 2, "home": 0, "away": 0,
		"goal_conceded_by": -1, "sent_off": []}
	eng.setup_kickoff(0, false)
	assert_true(_breach_ids().has(MatchPhaseConstraints.ID_GATE),
		"extra time without a required winner was not caught")


func test_a_throw_in_for_the_wrong_side_trips_the_restart_fact() -> void:
	var eng := _engine(7104)
	eng.ball.last_touch_team = 0
	eng._start_restart("throw_in", 0, Vector2(30.0, 0.0))
	assert_true(_breach_ids().has(MatchPhaseConstraints.ID_RESTART),
		"a throw-in to the side that last touched was not caught")


func test_the_throw_in_award_holds_every_opponent_two_metres_away() -> void:
	var eng := _engine(7116)
	var spot := Vector2(30.0, 0.0)
	for q in eng.players:
		if q.team == 1 and not q.sent_off:
			q.pos = spot + Vector2(0.0, 0.4)
	eng.ball.last_touch_team = 1
	eng._start_restart("throw_in", 0, spot)
	for q in eng.players:
		if q.team == 1 and not q.sent_off:
			assert_gte(q.pos.distance_to(spot), MatchPhaseRestartChecks.THROW_IN_STANDOFF,
				"an opponent stood %.2f m from the throw-in" % q.pos.distance_to(spot))
	assert_false(_breach_ids().has(MatchPhaseConstraints.ID_STANDOFF),
		"the stand-off was reported as breached after the award")


func test_the_throw_in_standoff_never_pulls_an_opponent_in() -> void:
	var eng := _engine(7117)
	var spot := Vector2(30.0, 0.0)
	var q = null
	for p in eng.players:
		if p.team == 1 and not p.sent_off and not p.is_gk:
			q = p
			break
	q.pos = spot + Vector2(0.0, 6.0)
	q.target = spot
	var before: float = q.pos.distance_to(spot)
	eng.ball.last_touch_team = 1
	eng._start_restart("throw_in", 0, spot)
	assert_gte(q.pos.distance_to(spot), before - 0.001, "the ring pulled a far opponent in")
	assert_gte(q.target.distance_to(spot), before - 0.001, "a far opponent was told to crowd the spot")


func test_an_opponent_inside_the_throw_in_ring_trips_the_standoff_fact() -> void:
	var eng := _engine(7118)
	var spot := Vector2(30.0, 0.0)
	for q in eng.players:
		if q.team == 1 and not q.sent_off:
			q.pos = spot + Vector2(0.0, 1.0)
	eng.ball.last_touch_team = 1
	eng.restart = {"type": "throw_in", "team": 0, "pos": spot, "taker": -1}
	var report := MatchPhaseConstraints.audit("restart", eng)
	assert_true(_ids(report).has(MatchPhaseConstraints.ID_STANDOFF),
		"an opponent inside the throw-in ring was not caught")


func test_the_goal_kick_award_walks_every_opponent_to_the_eighteen_yard_line() -> void:
	var eng := _engine(7119)
	var own_x: float = eng.own_goal_pos(0).x
	var mate = null
	for q in eng.players:
		if q.team == 1 and not q.sent_off:
			q.pos = Vector2(eng.pitch_x(0, 10.0), eng.W * 0.5)
			q.target = q.pos
		elif q.team == 0 and not q.is_gk and mate == null:
			mate = q
			q.pos = Vector2(eng.pitch_x(0, 10.0), eng.W * 0.5)
	var mate_pos: Vector2 = mate.pos
	eng.ball.last_touch_team = 1
	eng._start_restart("goal_kick", 0, eng.goal_kick_pos(0))
	for q in eng.players:
		if q.team == 1 and not q.sent_off:
			assert_almost_eq(q.pos.x, MatchRestartGeometry.box_front_x(own_x), 0.01,
				"an opponent was not walked to the 18-yard line")
			assert_almost_eq(q.pos.y, eng.W * 0.5, 0.01,
				"the walk-out changed the opponent's own width")
	assert_eq(mate.pos, mate_pos, "a teammate inside the area was moved")
	assert_false(_breach_ids().has(MatchPhaseConstraints.ID_BOX),
		"the goal-kick award reported %s" % JSON.stringify(_breach_ids()))


func test_the_goal_kick_award_reads_the_kicking_side_of_the_pitch() -> void:
	var eng := _engine(7124)
	var own_x: float = eng.own_goal_pos(1).x
	for q in eng.players:
		if q.team == 0 and not q.sent_off:
			q.pos = Vector2(eng.pitch_x(1, 10.0), eng.W * 0.5)
			q.target = q.pos
	eng.ball.last_touch_team = 0
	eng._start_restart("goal_kick", 1, eng.goal_kick_pos(1))
	for q in eng.players:
		if q.team == 0 and not q.sent_off:
			assert_almost_eq(q.pos.x, MatchRestartGeometry.box_front_x(own_x), 0.01,
				"a goal kick at the other end kept an opponent inside the area")


func test_the_goal_kick_hold_clamps_a_target_inside_the_box() -> void:
	var eng := _engine(7120)
	var own_x: float = eng.own_goal_pos(0).x
	eng.ball.last_touch_team = 1
	eng._start_restart("goal_kick", 0, eng.goal_kick_pos(0))
	var opp = _outfield(eng, 1)
	opp.pos = Vector2(eng.pitch_x(0, 30.0), eng.W * 0.5)
	opp.target = Vector2(eng.pitch_x(0, 8.0), eng.W * 0.5)
	eng._hold_box(0)
	assert_almost_eq(opp.target.x, MatchRestartGeometry.box_front_x(own_x), 0.01,
		"an inside target was not clamped to the 18-yard line")
	assert_almost_eq(opp.pos.x, eng.pitch_x(0, 30.0), 0.01,
		"an opponent already outside was pulled in")


func test_the_goal_kick_target_clamp_keeps_the_opponents_own_width() -> void:
	var eng := _engine(7126)
	var own_x: float = eng.own_goal_pos(0).x
	eng.ball.last_touch_team = 1
	eng._start_restart("goal_kick", 0, eng.goal_kick_pos(0))
	var opp = _outfield(eng, 1)
	opp.pos = Vector2(eng.pitch_x(0, 30.0), 24.0)
	opp.target = Vector2(eng.pitch_x(0, 8.0), 50.0)
	eng._hold_box(0)
	assert_almost_eq(opp.target.x, MatchRestartGeometry.box_front_x(own_x), 0.01,
		"an inside target was not clamped to the 18-yard line")
	assert_almost_eq(opp.target.y, 24.0, 0.01,
		"the target clamp moved the opponent off his own width")


func test_the_goal_kick_restart_tick_holds_the_box() -> void:
	var eng := _engine(7121)
	var own_x: float = eng.own_goal_pos(0).x
	eng.ball.last_touch_team = 1
	eng._start_restart("goal_kick", 0, eng.goal_kick_pos(0))
	eng.restart_timer = 1.0
	var opp = _outfield(eng, 1)
	opp.pos = Vector2(eng.pitch_x(0, 8.0), eng.W * 0.5)
	opp.target = opp.pos
	eng._update_restart(1.0 / 60.0)
	assert_false(MatchRestartGeometry.box_inside(opp.pos, own_x),
		"the restart tick let an opponent stay inside the area")
	assert_false(MatchRestartGeometry.box_inside(opp.target, own_x),
		"the restart tick left a target inside the area")


func test_the_goal_kick_hold_survives_live_ticks() -> void:
	var eng := _engine(7125)
	var own_x: float = eng.own_goal_pos(0).x
	eng.ball.last_touch_team = 1
	eng._start_restart("goal_kick", 0, eng.goal_kick_pos(0))
	for i in range(120):
		eng.tick()
		for q in eng.players:
			if q.team == 1 and not q.sent_off:
				assert_false(MatchRestartGeometry.box_inside(q.pos, own_x),
					"tick %d let an opponent inside the area" % i)


func test_an_opponent_inside_the_goal_kick_box_trips_the_box_fact() -> void:
	var eng := _engine(7122)
	eng.ball.last_touch_team = 1
	eng._start_restart("goal_kick", 0, eng.goal_kick_pos(0))
	var opp = _outfield(eng, 1)
	opp.pos = Vector2(eng.pitch_x(0, 8.0), eng.W * 0.5)
	MatchPhaseConstraints.clear()
	var report := MatchPhaseConstraints.audit("restart", eng)
	assert_true(_ids(report).has(MatchPhaseConstraints.ID_BOX),
		"an opponent inside the goal-kick area was not caught")


func test_the_goal_kick_box_plant_trips_the_box_fact() -> void:
	for item in _plant_cases():
		var plant: Dictionary = item
		if str(plant.get("name", "")) != "goal_kick_box_crowd":
			continue
		var report := MatchPhaseConstraints.replay(plant.get("steps", []))
		assert_true(_ids(report).has(MatchPhaseConstraints.ID_BOX),
			"the goal-kick box plant slipped: %s" % JSON.stringify(_ids(report)))


func test_the_team_standoff_crowd_plant_trips_the_standoff_fact() -> void:
	for item in _plant_cases():
		var plant: Dictionary = item
		if str(plant.get("name", "")) != "team_standoff_crowd":
			continue
		var report := MatchPhaseConstraints.replay(plant.get("steps", []))
		assert_true(_ids(report).has(MatchPhaseConstraints.ID_TEAM_STANDOFF),
			"the teammate standoff plant slipped: %s" % JSON.stringify(_ids(report)))


func test_the_team_standoff_award_pushes_a_teammate_out_to_335() -> void:
	for item in ["throw_in", "goal_kick", "corner", "free_kick"]:
		var kind := str(item)
		var eng := _engine(7301)
		var spot := Vector2(30.0, 0.0) if kind == "throw_in" else (
			eng.goal_kick_pos(0) if kind == "goal_kick" else (
				Vector2(105.0, 0.0) if kind == "corner" else Vector2(60.0, 34.0)))
		eng.ball.last_touch_team = 1
		eng._start_restart(kind, 0, spot)
		var mate = null
		for q in eng.players:
			if q.team == 0 and not q.sent_off and not q.is_gk:
				if q.id != int(eng.restart.get("taker", -1)):
					mate = q
					break
		mate.pos = spot + Vector2(1.0, 0.0)
		mate.target = spot
		eng._hold_team_standoff(kind, 0, spot, [])
		assert_gte(mate.pos.distance_to(spot), MatchRestartGeometry.TEAM_STANDOFF + 0.34,
			"the %s award did not push a teammate out to 3.35 m" % kind)
		assert_gte(mate.target.distance_to(spot), MatchRestartGeometry.TEAM_STANDOFF,
			"the %s award left a teammate target inside 3.0 m" % kind)


func test_the_team_standoff_never_pulls_a_far_teammate_in() -> void:
	var eng := _engine(7302)
	var spot := Vector2(30.0, 0.0)
	eng.ball.last_touch_team = 1
	eng._start_restart("throw_in", 0, spot)
	var mate = null
	for q in eng.players:
		if q.team == 0 and not q.sent_off and not q.is_gk:
			if q.id != int(eng.restart.get("taker", -1)):
				mate = q
				break
	mate.pos = spot + Vector2(0.0, 9.0)
	mate.target = spot
	var before: float = mate.pos.distance_to(spot)
	eng._hold_team_standoff("throw_in", 0, spot, [])
	assert_almost_eq(mate.pos.distance_to(spot), before, 0.001,
		"the standoff pulled a far teammate in")
	assert_gte(mate.target.distance_to(spot), before - 0.001,
		"a far teammate was told to crowd the spot")


func test_the_taker_is_exempt_from_the_team_standoff() -> void:
	var eng := _engine(7303)
	var spot := Vector2(30.0, 0.0)
	eng.ball.last_touch_team = 1
	eng._start_restart("throw_in", 0, spot)
	var taker = eng.by_id.get(int(eng.restart.get("taker", -1)), null)
	taker.pos = spot + Vector2(-0.7, 0.0)
	eng._hold_team_standoff("throw_in", 0, spot, [])
	assert_lte(taker.pos.distance_to(spot), 1.0, "the taker was pushed off his spot")


func test_the_corner_runners_are_exempt_while_on_their_spots() -> void:
	var eng := _engine(7304)
	var spot := Vector2(105.0, 0.0)
	eng.ball.last_touch_team = 1
	eng._start_restart("corner", 0, spot)
	eng.restart_timer = 1.0
	eng._update_restart(1.0 / 60.0)
	var runners: Array = eng.restart.get("corner_runners", [])
	assert_gte(runners.size(), 1, "the corner did not assign box runners")
	var runner = eng.by_id.get(int(runners[0]), null)
	runner.pos = spot + Vector2(-1.0, 1.0)
	runner.target = runner.pos
	eng._hold_team_standoff("corner", 0, spot, runners)
	assert_lte(runner.pos.distance_to(spot), 1.5,
		"the teammate standoff pushed a corner runner off his set spot")


func test_a_teammate_inside_the_standoff_trips_the_fact() -> void:
	var eng := _engine(7305)
	var spot := Vector2(30.0, 0.0)
	eng.ball.last_touch_team = 1
	eng._start_restart("throw_in", 0, spot)
	var mate = null
	for q in eng.players:
		if q.team == 0 and not q.sent_off and not q.is_gk:
			if q.id != int(eng.restart.get("taker", -1)):
				mate = q
				break
	mate.pos = spot + Vector2(0.0, 2.0)
	MatchPhaseConstraints.clear()
	var report := MatchPhaseConstraints.audit("restart", eng)
	assert_true(_ids(report).has(MatchPhaseConstraints.ID_TEAM_STANDOFF),
		"a teammate inside 3.0 m was not caught")


func test_a_mid_restart_move_reapplies_the_box_hold() -> void:
	var eng := _engine(7330)
	var own_x: float = eng.own_goal_pos(0).x
	eng.ball.last_touch_team = 1
	eng._start_restart("goal_kick", 0, eng.goal_kick_pos(0))
	var opp = _outfield(eng, 1)
	opp.pos = Vector2(MatchRestartGeometry.box_front_x(own_x) - 0.8, eng.W * 0.5)
	opp.target = Vector2(eng.pitch_x(0, 8.0), eng.W * 0.5)
	eng._hold_restart_after_move()
	assert_false(MatchRestartGeometry.box_inside(opp.pos, own_x),
		"a mid-restart move left an opponent inside the box")
	assert_false(MatchRestartGeometry.box_inside(opp.target, own_x),
		"a mid-restart move left a target inside the box")
	eng.phase = "play"
	opp.pos = Vector2(MatchRestartGeometry.box_front_x(own_x) - 0.8, eng.W * 0.5)
	eng._hold_restart_after_move()
	assert_true(MatchRestartGeometry.box_inside(opp.pos, own_x),
		"the hold kept running after the restart ended")


func test_the_opponent_holds_strip_inward_velocity_and_survive_live_chase() -> void:
	for item in ["goal_kick", "throw_in", "corner", "free_kick"]:
		var kind := str(item)
		for seed_in in range(1, 9):
			var eng := _engine(7310 + seed_in)
			var spot := Vector2(30.0, 0.0) if kind == "throw_in" else (
				eng.goal_kick_pos(0) if kind == "goal_kick" else (
					Vector2(105.0, 0.0) if kind == "corner" else Vector2(60.0, 34.0)))
			eng.ball.last_touch_team = 1
			var own_x: float = eng.own_goal_pos(0).x
			eng._start_restart(kind, 0, spot)
			eng.restart_timer = 1.0
			var opp = null
			for q in eng.players:
				if q.team == 1 and not q.sent_off and not q.is_gk:
					opp = q
					break
			if kind == "goal_kick":
				opp.pos = Vector2(MatchRestartGeometry.box_front_x(own_x) - 0.5, eng.W * 0.5)
				opp.target = Vector2(eng.pitch_x(0, 8.0), eng.W * 0.5)
				opp.vel = Vector2(-8.0, 0.0)
			elif kind == "throw_in":
				opp.pos = spot + Vector2(0.0, 1.9)
				opp.target = spot
				opp.vel = Vector2(0.0, -8.0)
			else:
				var radius: float = MatchRestartGeometry.ring_radius(kind)
				opp.pos = spot + Vector2(-radius, 0.0)
				opp.target = spot
				opp.vel = Vector2(8.0, 0.0)
			for i in range(3):
				eng.tick()
				if kind == "goal_kick":
					assert_false(MatchRestartGeometry.box_inside(opp.pos, own_x),
						"%s seed %d tick %d let an opponent inside the area"
						% [kind, seed_in, i])
				else:
					var need: float = MatchRestartGeometry.ring_radius(kind)
					assert_gte(opp.pos.distance_to(spot), need - 0.001,
						"%s seed %d tick %d let an opponent inside the ring"
						% [kind, seed_in, i])


func test_the_opponent_holds_keep_the_cleared_state_after_each_full_tick() -> void:
	for item in ["goal_kick", "throw_in", "corner", "free_kick"]:
		var kind := str(item)
		var eng := _engine(7320)
		var spot := Vector2(30.0, 0.0) if kind == "throw_in" else (
			eng.goal_kick_pos(0) if kind == "goal_kick" else (
				Vector2(105.0, 0.0) if kind == "corner" else Vector2(60.0, 34.0)))
		eng.ball.last_touch_team = 1
		var own_x: float = eng.own_goal_pos(0).x
		eng._start_restart(kind, 0, spot)
		eng.restart_timer = 1.0
		for q in eng.players:
			if q.team != 1 or q.sent_off or q.is_gk:
				continue
			if kind == "goal_kick":
				q.pos = Vector2(MatchRestartGeometry.box_front_x(own_x), eng.W * 0.5)
				q.vel = Vector2(-6.0, 0.0)
			elif kind == "throw_in":
				q.pos = spot + Vector2(0.0, 2.0)
				q.vel = Vector2(0.0, -6.0)
			else:
				var radius: float = MatchRestartGeometry.ring_radius(kind)
				q.pos = spot + Vector2(-radius, 0.0)
				q.vel = Vector2(6.0, 0.0)
		eng.tick()
		for q in eng.players:
			if q.team != 1 or q.sent_off:
				continue
			if kind == "goal_kick":
				assert_false(MatchRestartGeometry.box_inside(q.pos, own_x),
					"a full tick let an opponent inside the area")
			else:
				assert_gte(q.pos.distance_to(spot), MatchRestartGeometry.ring_radius(kind) - 0.001,
					"a full tick let an opponent inside the ring")


func test_the_team_standoff_holds_over_live_chase_ticks() -> void:
	var eng := _engine(7330)
	var spot := Vector2(30.0, 0.0)
	eng.ball.last_touch_team = 1
	eng._start_restart("throw_in", 0, spot)
	eng.restart_timer = 1.0
	var mate = null
	for q in eng.players:
		if q.team == 0 and not q.sent_off and not q.is_gk:
			if q.id != int(eng.restart.get("taker", -1)):
				mate = q
				break
	mate.pos = spot + Vector2(0.0, 2.5)
	mate.target = spot
	mate.vel = Vector2(0.0, -7.0)
	for i in range(5):
		eng.tick()
		assert_gte(mate.pos.distance_to(spot), MatchRestartGeometry.TEAM_STANDOFF - 0.001,
			"tick %d let a teammate crowd the spot" % i)
	assert_false(_breach_ids().has(MatchPhaseConstraints.ID_TEAM_STANDOFF),
		"a chasing teammate standoff breach stuck after the tick")


func test_the_restart_audit_commits_the_post_move_state() -> void:
	var eng := _engine(7340)
	var own_x: float = eng.own_goal_pos(0).x
	eng.ball.last_touch_team = 1
	eng._start_restart("goal_kick", 0, eng.goal_kick_pos(0))
	eng.restart_timer = 1.0
	var opp = _outfield(eng, 1)
	opp.pos = Vector2(MatchRestartGeometry.box_front_x(own_x), eng.W * 0.5)
	opp.vel = Vector2(-8.0, 0.0)
	MatchPhaseConstraints.clear()
	eng.tick()
	assert_false(MatchRestartGeometry.box_inside(opp.pos, own_x),
		"the post-move hold left an opponent inside the box")
	assert_false(_breach_ids().has(MatchPhaseConstraints.ID_BOX),
		"the post-move audit faulted the cleared state")


func test_seeded_inward_chase_never_leaks_after_a_tick() -> void:
	var rng := RandomNumberGenerator.new()
	for seed_in in range(1, 61):
		rng.seed = seed_in
		var kind: String = ["goal_kick", "throw_in", "corner", "free_kick"][seed_in % 4]
		var eng := _engine(7350 + seed_in)
		var spot := Vector2(30.0, 0.0) if kind == "throw_in" else (
			eng.goal_kick_pos(0) if kind == "goal_kick" else (
				Vector2(105.0, 0.0) if kind == "corner" else Vector2(60.0, 34.0)))
		eng.ball.last_touch_team = 1
		var own_x: float = eng.own_goal_pos(0).x
		eng._start_restart(kind, 0, spot)
		eng.restart_timer = 1.0
		for q in eng.players:
			if q.team != 1 or q.sent_off or q.is_gk:
				continue
			var inward: float = rng.randf_range(4.0, 10.0)
			if kind == "goal_kick":
				q.pos = Vector2(MatchRestartGeometry.box_front_x(own_x) - rng.randf_range(0.0, 1.0),
					eng.W * 0.5 + rng.randf_range(-4.0, 4.0))
				q.vel = Vector2(-absf(inward), rng.randf_range(-2.0, 2.0))
			elif kind == "throw_in":
				q.pos = spot + Vector2(0.0, rng.randf_range(1.5, 2.0))
				q.vel = Vector2(rng.randf_range(-2.0, 2.0), -absf(inward))
			else:
				var radius: float = MatchRestartGeometry.ring_radius(kind)
				var ang: float = rng.randf_range(-0.5, 0.5)
				q.pos = spot + Vector2(-cos(ang), sin(ang)) * radius
				q.vel = Vector2(cos(ang), -sin(ang)) * absf(inward)
		eng.tick()
		for q in eng.players:
			if q.team != 1 or q.sent_off:
				continue
			if kind == "goal_kick":
				assert_false(MatchRestartGeometry.box_inside(q.pos, own_x),
					"seed %d leaked an opponent into the goal-kick area" % seed_in)
			else:
				assert_gte(q.pos.distance_to(spot), MatchRestartGeometry.ring_radius(kind) - 0.001,
					"seed %d leaked an opponent into the %s ring" % [seed_in, kind])


func test_a_score_without_goals_trips_the_score_fact() -> void:
	var eng := _engine(7105)
	eng.score = [2, 0]
	var report := MatchPhaseConstraints.audit("tick", eng)
	assert_true(_ids(report).has(MatchPhaseConstraints.ID_SCORE),
		"a score with no goal events was not caught")


func test_a_returning_sent_off_player_trips_the_send_off_fact() -> void:
	var eng := _engine(7106)
	var p = eng.players[0]
	p.sent_off = false
	eng.phase_audit = {"phase": str(eng.phase), "half": int(eng.half), "home": 0, "away": 0,
		"goal_conceded_by": -1, "sent_off": [int(p.id)]}
	var report := MatchPhaseConstraints.audit("tick", eng)
	assert_true(_ids(report).has(MatchPhaseConstraints.ID_SENDOFF),
		"a sent-off player who returned was not caught")


func test_a_sent_off_player_holding_the_ball_trips_the_send_off_fact() -> void:
	var eng := _engine(7114)
	var p = eng.players[0]
	p.sent_off = true
	eng.ball.owner_id = int(p.id)
	eng.phase_audit = {"phase": str(eng.phase), "half": int(eng.half), "home": 0, "away": 0,
		"goal_conceded_by": -1, "sent_off": [int(p.id)]}
	var report := MatchPhaseConstraints.audit("tick", eng)
	assert_true(_ids(report).has(MatchPhaseConstraints.ID_SENDOFF),
		"a sent-off player holding the ball was not caught")


func test_a_short_side_that_plays_on_trips_the_floor_fact() -> void:
	MatchPhaseConstraints.clear()
	var report := MatchPhaseConstraints.replay([
		{"phase": "play", "half": 1, "score": [0, 0],
			"on_pitch": [6, 11], "abandoned": false}])
	assert_true(_ids(report).has(MatchPhaseConstraints.ID_FLOOR),
		"a side short of seven that played on was not caught")


func test_an_abandoned_match_outside_full_time_trips_the_floor_fact() -> void:
	MatchPhaseConstraints.clear()
	var report := MatchPhaseConstraints.replay([
		{"phase": "play", "half": 1, "score": [0, 0],
			"on_pitch": [11, 11], "abandoned": true}])
	assert_true(_ids(report).has(MatchPhaseConstraints.ID_FLOOR),
		"an abandoned match still in play was not caught")


func test_a_short_side_keeping_its_lead_trips_the_award_fact() -> void:
	var eng := _engine(7115)
	var sent := 0
	for p in eng.players:
		if p.team == 0 and sent < 5:
			p.sent_off = true
			sent += 1
	eng._touch_squad()
	eng.abandoned = true
	eng.phase = "full_time"
	eng.finished = true
	eng.half = 2
	eng.score = [2, 1]
	eng.abandon_reason = MatchFloor.REASON_SIDE
	eng.abandon_live = [2, 1]
	eng.phase_audit = {"phase": "full_time", "half": 2, "home": 2, "away": 1,
		"goal_conceded_by": -1, "sent_off": MatchPhaseEnd.sent_off_ids(eng)}
	var report := MatchPhaseConstraints.audit("tick", eng)
	assert_true(_ids(report).has(MatchPhaseConstraints.ID_AWARD),
		"a short side that kept a 2-1 lead was not caught")
	assert_false(_ids(report).has(MatchPhaseConstraints.ID_FLOOR),
		"full time after an abandon was faulted: %s" % JSON.stringify(_ids(report)))


func test_a_faithful_forfeit_award_stands() -> void:
	MatchPhaseConstraints.clear()
	var report := MatchPhaseConstraints.replay([
		{"phase": "full_time", "half": 2, "score": [0, 3], "finished": true,
			"on_pitch": [6, 11], "abandoned": true,
			"abandon_reason": MatchFloor.REASON_SIDE, "abandon_live": [0, 0]}])
	assert_false(_ids(report).has(MatchPhaseConstraints.ID_AWARD),
		"a 0-3 forfeit of a 0-0 was faulted: %s" % JSON.stringify(_ids(report)))
	assert_false(_ids(report).has(MatchPhaseConstraints.ID_FLOOR),
		"full time after a forfeit was faulted")


func test_a_void_abandon_does_not_take_a_forfeit_award() -> void:
	MatchPhaseConstraints.clear()
	var report := MatchPhaseConstraints.replay([
		{"phase": "full_time", "half": 2, "score": [0, 0], "finished": true,
			"on_pitch": [6, 5], "abandoned": true,
			"abandon_reason": MatchFloor.REASON_BOTH, "abandon_live": [1, 1]}])
	assert_false(_ids(report).has(MatchPhaseConstraints.ID_AWARD),
		"a void was given a forfeit award: %s" % JSON.stringify(_ids(report)))


func test_a_full_strength_abandon_does_not_invent_an_award() -> void:
	MatchPhaseConstraints.clear()
	var report := MatchPhaseConstraints.replay([
		{"phase": "full_time", "half": 2, "score": [1, 0], "finished": true,
			"on_pitch": [11, 11], "abandoned": true,
			"abandon_reason": MatchFloor.REASON_SIDE, "abandon_live": [1, 0]}])
	assert_false(_ids(report).has(MatchPhaseConstraints.ID_AWARD),
		"a full-strength abandon invented an award: %s" % JSON.stringify(_ids(report)))


func test_a_live_match_does_not_take_an_abandon_award() -> void:
	MatchPhaseConstraints.clear()
	var report := MatchPhaseConstraints.replay([
		{"phase": "play", "half": 1, "score": [2, 1],
			"on_pitch": [6, 11], "abandoned": false,
			"abandon_reason": MatchFloor.REASON_SIDE, "abandon_live": [2, 1]}])
	assert_false(_ids(report).has(MatchPhaseConstraints.ID_AWARD),
		"a live match took a forfeit award: %s" % JSON.stringify(_ids(report)))
	assert_true(_ids(report).has(MatchPhaseConstraints.ID_FLOOR),
		"a short side still in play was not caught")


func test_a_goal_without_its_kickoff_trips_the_goal_fact() -> void:
	var eng := _engine(7107)
	eng.phase_audit = {"phase": "goal", "half": 1, "home": 0, "away": 1,
		"goal_conceded_by": 0, "sent_off": []}
	MatchPhaseConstraints.audit("play", eng)
	assert_true(_breach_ids().has(MatchPhaseConstraints.ID_GOAL),
		"a goal followed by play instead of a kickoff was not caught")


func test_half_time_closing_the_wrong_half_trips_the_gate_fact() -> void:
	var eng := _engine(7108)
	eng.half = 2
	eng.phase_audit = {"phase": "play", "half": 2, "home": 0, "away": 0,
		"goal_conceded_by": -1, "sent_off": []}
	MatchPhaseConstraints.audit("half_time", eng)
	assert_true(_breach_ids().has(MatchPhaseConstraints.ID_GATE),
		"half-time closing the second half was not caught")


func test_possession_kept_by_the_wrong_side_trips_the_restart_fact() -> void:
	MatchPhaseConstraints.clear()
	var report := MatchPhaseConstraints.replay([
		{"phase": "restart", "half": 1, "score": [0, 0],
			"restart": {"type": "kickoff", "team": 1, "pos": Vector2(52.5, 34.0),
				"last_touch": -1}, "possession_team": 0}])
	assert_true(_ids(report).has(MatchPhaseConstraints.ID_RESTART),
		"a restart to side 1 with possession on side 0 was not caught")


func test_the_out_oracle_faults_a_touch_after_the_crossing() -> void:
	var eng := _engine(7120)
	eng.phase = "play"
	eng.ball.pos = Vector2(30.0, -0.4)
	eng.ball.last_touch_team = 0
	eng._lock_ball_out()
	MatchPhaseConstraints.clear()
	eng.ball.last_touch_id += 1
	var report := MatchPhaseConstraints.audit("out", eng)
	assert_true(_ids(report).has(MatchPhaseConstraints.ID_OUT),
		"a touch after the ball went out slipped")


func test_the_out_oracle_faults_a_claim_while_out() -> void:
	var eng := _engine(7121)
	eng.phase = "play"
	eng.ball.pos = Vector2(30.0, -0.4)
	eng.ball.last_touch_team = 0
	eng._lock_ball_out()
	MatchPhaseConstraints.clear()
	eng.ball.owner_id = int(eng.players[0].id)
	var report := MatchPhaseConstraints.audit("out", eng)
	assert_true(_ids(report).has(MatchPhaseConstraints.ID_OUT),
		"a claim while the ball was out slipped")


func test_the_coast_oracle_faults_a_runoff_past_three_metres() -> void:
	var eng := _engine(7122)
	eng.phase = "play"
	eng.ball.pos = Vector2(30.0, -0.4)
	eng.ball.last_touch_team = 0
	eng._lock_ball_out()
	MatchPhaseConstraints.clear()
	eng.ball.pos.y = -3.2
	var report := MatchPhaseConstraints.audit("out", eng)
	assert_true(_ids(report).has(MatchPhaseConstraints.ID_COAST),
		"a run-off past 3 m slipped")


func test_a_clean_coast_is_silent() -> void:
	var eng := _engine(7123)
	eng.phase = "play"
	eng.ball.pos = Vector2(30.0, -0.4)
	eng.ball.vel = Vector2(0.0, -1.0)
	eng.ball.last_touch_team = 0
	eng._lock_ball_out()
	var report := MatchPhaseConstraints.audit("out", eng)
	assert_false(_ids(report).has(MatchPhaseConstraints.ID_OUT),
		"a clean coast reported %s" % JSON.stringify(_ids(report)))
	assert_false(_ids(report).has(MatchPhaseConstraints.ID_COAST),
		"a clean coast reported %s" % JSON.stringify(_ids(report)))


func test_the_restart_oracle_faults_a_mid_coast_snap() -> void:
	var eng := _engine(7124)
	var facts := _out_facts("throw_in", 1, 0, Vector2(30.0, 0.0), 0.0, 0.5, 5.0)
	eng.ball.last_touch_team = 0
	eng._start_restart("throw_in", 1, Vector2(30.0, 0.0), false, facts)
	assert_true(_breach_ids().has(MatchPhaseConstraints.ID_OUT_SNAP),
		"a restart snapped mid-coast")


func test_the_restart_oracle_faults_a_wrong_out_kind() -> void:
	var eng := _engine(7125)
	var facts := _out_facts("goal_kick", 1, 0, Vector2(eng.L, 10.0), eng.L, 3.0, 0.0)
	facts["defender"] = 1
	eng.ball.last_touch_team = 0
	eng._start_restart("corner", 0, Vector2(eng.L, 0.0), false, facts)
	assert_true(_breach_ids().has(MatchPhaseConstraints.ID_OUT_KIND),
		"a goal-line exit with the wrong restart kind slipped")


func test_the_restart_oracle_faults_a_spot_off_the_crossed_line() -> void:
	var eng := _engine(7126)
	var facts := _out_facts("corner", 0, 1, Vector2(eng.L, 10.0), eng.L, 3.0, 0.0)
	facts["defender"] = 1
	eng.ball.last_touch_team = 1
	eng._start_restart("corner", 0, Vector2(eng.L, 60.0), false, facts)
	assert_true(_breach_ids().has(MatchPhaseConstraints.ID_OUT_SPOT),
		"a corner on the wrong flag slipped")


func test_a_clean_out_restart_is_silent() -> void:
	var eng := _engine(7127)
	var facts := _out_facts("throw_in", 1, 0, Vector2(30.0, 0.0), 0.0, 2.5, 0.04)
	eng.ball.last_touch_team = 0
	eng._start_restart("throw_in", 1, Vector2(30.0, 0.0), false, facts)
	assert_false(_breach_ids().has(MatchPhaseConstraints.ID_OUT_KIND),
		"a clean out restart reported %s" % JSON.stringify(_breach_ids()))
	assert_false(_breach_ids().has(MatchPhaseConstraints.ID_OUT_SNAP),
		"a clean out restart snapped early")
	assert_false(_breach_ids().has(MatchPhaseConstraints.ID_OUT_SPOT),
		"a clean out restart moved its spot")


func _placement_facts(kind: String) -> Dictionary:
	var facts := _throw_in_facts(3.0, 0.0)
	if kind == "corner":
		facts["line"] = "goal_line"
		facts["axis"] = "x"
		facts["side"] = 105.0
		facts["cross"] = Vector2(105.0, 10.0)
		facts["kind"] = "corner"
		facts["team"] = 0
		facts["defender"] = 1
		facts["last_touch"] = 1
		facts["possession"] = 0
		facts["end_pos"] = Vector2(107.5, 10.0)
	elif kind == "goal_kick":
		facts["line"] = "goal_line"
		facts["axis"] = "x"
		facts["side"] = 0.0
		facts["cross"] = Vector2(0.0, 20.0)
		facts["kind"] = "goal_kick"
		facts["team"] = 0
		facts["defender"] = 0
		facts["last_touch"] = 1
		facts["possession"] = 0
		facts["end_pos"] = Vector2(-2.5, 20.0)
	else:
		facts["end_pos"] = Vector2(30.0, -2.5)
	facts["end_z"] = 0.2
	return facts


func _placement_spot(eng: MatchEngine, kind: String) -> Vector2:
	match kind:
		"corner":
			return Vector2(eng.L, 0.0)
		"goal_kick":
			return eng.goal_kick_pos(0)
	return Vector2(30.0, 0.0)


func test_the_placement_helper_fades_out_hides_and_fades_in() -> void:
	var end := Vector2(30.0, -2.4)
	var spot := Vector2(30.0, 0.0)
	for raw_kind in ["goal_kick", "corner", "throw_in"]:
		var kind := str(raw_kind)
		var restart := {"type": kind, "pos": spot,
			"out": {"end_pos": end, "end_z": 0.4}, "place_elapsed": 0.0}
		var start: Dictionary = MatchOutSheet.place_state(restart)
		assert_eq(start["pos"], end, "%s did not start at the coast end point" % kind)
		assert_almost_eq(float(start["alpha"]), 1.0, 0.001,
			"%s did not start fully visible" % kind)
		assert_false(bool(start["placed"]), "%s started placed" % kind)
		restart["place_elapsed"] = 0.125
		var fading_out: Dictionary = MatchOutSheet.place_state(restart)
		assert_eq(fading_out["pos"], end, "%s moved during its fade-out" % kind)
		assert_almost_eq(float(fading_out["alpha"]), 0.5, 0.001,
			"%s did not fade out linearly" % kind)
		restart["place_elapsed"] = 0.5
		var hidden: Dictionary = MatchOutSheet.place_state(restart)
		assert_eq(hidden["pos"], end, "%s left the run-off before the fade-in" % kind)
		assert_almost_eq(float(hidden["alpha"]), 0.0, 0.001,
			"%s was visible during the hidden retrieval gap" % kind)
		assert_false(bool(hidden["placed"]), "%s was placed during the hidden gap" % kind)
		restart["place_elapsed"] = 0.875
		var fading_in: Dictionary = MatchOutSheet.place_state(restart)
		assert_eq(fading_in["pos"], spot, "%s did not fade in on the restart spot" % kind)
		assert_almost_eq(float(fading_in["alpha"]), 0.5, 0.001,
			"%s did not fade in linearly" % kind)
		assert_false(bool(fading_in["placed"]), "%s was placed mid fade-in" % kind)
		restart["place_elapsed"] = 1.0
		var done: Dictionary = MatchOutSheet.place_state(restart)
		assert_eq(done["pos"], spot, "%s did not settle on the spot" % kind)
		assert_almost_eq(float(done["alpha"]), 1.0, 0.001,
			"%s did not settle fully visible" % kind)
		assert_true(bool(done["placed"]), "%s was not placed at 1.00 s" % kind)
		assert_almost_eq(float(done["z"]), 0.0, 0.001,
			"%s kept its run-off height on the spot" % kind)
		restart["place_elapsed"] = 0.1
		assert_eq(MatchOutSheet.camera_pos(restart), end,
			"%s moved the camera off the exit during fade-out" % kind)
		restart["place_elapsed"] = 0.3
		assert_eq(MatchOutSheet.camera_pos(restart), spot,
			"%s did not aim the camera at the spot during the hidden gap" % kind)
	for raw_kind in ["kickoff", "free_kick", "penalty"]:
		var kind := str(raw_kind)
		var immediate: Dictionary = MatchOutSheet.place_state(
			{"type": kind, "pos": spot, "place_elapsed": 0.0})
		assert_true(bool(immediate["placed"]), "%s was not immediately placed" % kind)
		assert_almost_eq(float(immediate["alpha"]), 1.0, 0.001,
			"%s did not start at full opacity" % kind)
		assert_eq(immediate["pos"], spot, "%s was not placed on its spot" % kind)


func test_an_out_restart_runs_the_placement_transition_on_match_time() -> void:
	var eng := _engine(7140)
	eng.phase = "play"
	eng.ball.pos = Vector2(30.0, -0.2)
	eng.ball.vel = Vector2(0.0, -6.0)
	eng.ball.z = 0.35
	eng.ball.vz = 0.0
	eng.ball.last_touch_team = 0
	eng._lock_ball_out()
	var ticks := 0
	while eng.out_of_play and ticks < 600:
		eng._ball_physics(1.0 / 60.0)
		eng._update_out(1.0 / 60.0)
		ticks += 1
	assert_eq(eng.phase, "restart", "the out ball never reached its restart")
	var out: Dictionary = eng.restart.get("out", {})
	assert_true(out.has("end_pos"), "the out restart did not record its coast end point")
	assert_true(out.has("end_z"), "the out restart did not record its coast end height")
	var end_pos: Vector2 = out["end_pos"]
	var spot: Vector2 = eng.restart["pos"]
	assert_gt(end_pos.distance_to(spot), 0.5,
		"the out restart's coast end point sat on the spot")
	assert_almost_eq(float(eng.restart.get("place_elapsed", -1.0)), 0.0, 0.001,
		"the out restart did not start its placement at zero")
	var hidden_alpha := 1.0
	var placed_at := -1.0
	var early_spot := false
	for i in range(60):
		eng.clock += 1.0 / 60.0
		eng._update_restart(1.0 / 60.0)
		if eng.phase != "restart":
			break
		var place: Dictionary = eng.ball_placement()
		var elapsed := float(eng.restart.get("place_elapsed", 0.0))
		if elapsed < 0.75 - 0.001 and (place["pos"] as Vector2).distance_to(spot) <= 0.01:
			early_spot = true
		if elapsed > 0.25 and elapsed < 0.75:
			hidden_alpha = minf(hidden_alpha, float(place["alpha"]))
		if bool(place["placed"]):
			placed_at = elapsed
		MatchPhaseConstraints.audit("restart", eng)
	assert_false(early_spot, "the ball was marked on its restart spot before 0.75 s")
	assert_almost_eq(hidden_alpha, 0.0, 0.001,
		"the ball was visible during the hidden retrieval gap")
	assert_true(placed_at >= 1.0 - 0.001,
		"the ball placement finished at %.2f s, before 1.00 s" % placed_at)


func test_out_placement_advances_on_match_time_with_zero_rng_draws() -> void:
	for raw_kind in ["goal_kick", "corner", "throw_in"]:
		var kind := str(raw_kind)
		var eng := _engine(7150)
		eng.phase = "play"
		var facts := _placement_facts(kind)
		eng.ball.last_touch_team = int(facts["last_touch"])
		eng.clock = 100.0
		eng._start_restart(kind, int(facts["team"]), _placement_spot(eng, kind),
			false, facts)
		var before_helper: int = eng.rng.state
		MatchOutSheet.place_state(eng.restart)
		assert_eq(eng.rng.state, before_helper,
			"%s placement helper drew from the match RNG" % kind)
		for i in range(60):
			eng.clock += 1.0 / 60.0
			eng._update_restart(1.0 / 60.0)
			assert_almost_eq(float(eng.restart.get("place_elapsed", 0.0)),
				float(i + 1) / 60.0, 0.001,
				"%s placement clock drifted at tick %d" % [kind, i + 1])
			assert_true(bool(eng.restart.get("place_rng_ok", false)),
				"%s placement drew from the match RNG at tick %d" % [kind, i + 1])
		assert_false(_out_ids(MatchPhaseConstraints.breaches()).has(
			MatchPhaseOutConstraints.ID_PLACE),
			"%s placement reported %s" % [kind, JSON.stringify(_breach_ids())])
	var a := _engine(7151)
	var b := _engine(7151)
	for e in [a, b]:
		e.phase = "play"
		e.ball.last_touch_team = 0
		e._start_restart("throw_in", 1, Vector2(30.0, 0.0), false,
			_placement_facts("throw_in"))
	for i in range(45):
		for e in [a, b]:
			e.clock += 1.0 / 60.0
			e._update_restart(1.0 / 60.0)
	assert_eq(JSON.stringify(a.to_dict()), JSON.stringify(b.to_dict()),
		"the same seed produced two different placement states")


func test_non_out_restarts_are_immediately_placed() -> void:
	var eng := _engine(7152)
	eng.setup_kickoff(0, false)
	var kickoff: Dictionary = eng.ball_placement()
	assert_true(bool(kickoff["placed"]), "the kick-off was not immediately placed")
	assert_almost_eq(float(kickoff["alpha"]), 1.0, 0.001,
		"the kick-off did not start fully visible")
	assert_eq(kickoff["pos"], MatchEngine.CENTER, "the kick-off ball left the centre")
	for raw_kind in ["free_kick", "penalty"]:
		var kind := str(raw_kind)
		var spot: Vector2 = eng.penalty_spot_pos(0) if kind == "penalty" \
			else Vector2(60.0, 34.0)
		eng._start_restart(kind, 0, spot)
		var place: Dictionary = eng.ball_placement()
		assert_true(bool(place["placed"]), "a %s was not immediately placed" % kind)
		assert_almost_eq(float(place["alpha"]), 1.0, 0.001,
			"a %s did not start fully visible" % kind)
		assert_eq(place["pos"], spot, "a %s was not placed on its spot" % kind)
		eng.phase = "play"


func test_a_snapshot_during_the_fade_carries_the_placement_for_replay() -> void:
	var eng := _engine(7153)
	eng.clock = 200.0
	var facts := _placement_facts("throw_in")
	eng.ball.last_touch_team = int(facts["last_touch"])
	eng._start_restart("throw_in", 1, Vector2(30.0, 0.0), false, facts)
	for i in range(30):
		eng.clock += 1.0 / 60.0
		eng._update_restart(1.0 / 60.0)
	var hidden: Dictionary = eng.to_dict()
	var ball_hidden: Dictionary = hidden["ball"]
	assert_almost_eq(float(ball_hidden.get("alpha", -1.0)), 0.0, 0.01,
		"the snapshot dropped the hidden ball opacity")
	assert_eq(ball_hidden.get("place_pos", Vector2.ZERO), Vector2(30.0, -2.5),
		"the snapshot moved the hidden ball onto the spot")
	assert_almost_eq(float(ball_hidden.get("place_z", -1.0)), 0.2, 0.01,
		"the snapshot dropped the run-off height")
	for i in range(23):
		eng.clock += 1.0 / 60.0
		eng._update_restart(1.0 / 60.0)
	var fading: Dictionary = eng.to_dict()
	var clip := GoalHighlight.from_snapshots([hidden, fading], {"seed": 1})
	assert_false(clip.is_empty(), "the placement snapshots did not build a clip")
	var frames: Array = clip["frames"]
	assert_almost_eq(GoalHighlight.ball_alpha(frames[0]), 0.0, 0.01,
		"the replay showed the ball during the hidden gap")
	assert_almost_eq(GoalHighlight.ball_alpha(frames[1]), 0.53, 0.04,
		"the replay did not carry the fade-in opacity")
	var at_in: Vector3 = GoalHighlight.ball_at(frames[1])
	assert_almost_eq(at_in.x, 30.0, 0.01, "the replay fade-in left the restart spot")
	assert_almost_eq(at_in.y, 0.0, 0.01, "the replay fade-in left the restart spot")


func test_the_placement_oracle_faults_broken_restart_state() -> void:
	var clean := {"type": "throw_in", "pos": Vector2(30.0, 0.0),
		"place_elapsed": 0.5, "place_clock": 10.0, "place_rng_ok": true,
		"base_delay": 1.5, "out": {"end_pos": Vector2(30.0, -2.5), "end_z": 0.2}}
	assert_eq(MatchPhaseOutConstraints.placement_checks(clean, 10.5, 1.0).size(), 0,
		"a clean hidden restart was faulted")
	var missing := clean.duplicate(true)
	(missing["out"] as Dictionary).erase("end_pos")
	assert_true(_out_ids(MatchPhaseOutConstraints.placement_checks(missing, 10.5, 1.0)).has(
		MatchPhaseOutConstraints.ID_PLACE),
		"a restart with no coast end point slipped")
	var drift := clean.duplicate(true)
	assert_true(_out_ids(MatchPhaseOutConstraints.placement_checks(drift, 11.0, 1.0)).has(
		MatchPhaseOutConstraints.ID_PLACE),
		"a placement clock off match time slipped")
	var drawn := clean.duplicate(true)
	drawn["place_rng_ok"] = false
	assert_true(_out_ids(MatchPhaseOutConstraints.placement_checks(drawn, 10.5, 1.0)).has(
		MatchPhaseOutConstraints.ID_PLACE),
		"a placement RNG draw slipped")
	var early := clean.duplicate(true)
	early["place_elapsed"] = 0.6
	assert_true(_out_ids(MatchPhaseOutConstraints.placement_checks(early, 10.6, 0.0)).has(
		MatchPhaseOutConstraints.ID_PLACE),
		"a restart ready before placement finished slipped")
	var no_clock := clean.duplicate(true)
	no_clock.erase("place_elapsed")
	assert_true(_out_ids(MatchPhaseOutConstraints.placement_checks(no_clock, 10.5, 1.0)).has(
		MatchPhaseOutConstraints.ID_PLACE),
		"a restart with no placement clock slipped")
	var non_out := {"type": "free_kick", "pos": Vector2(60.0, 34.0)}
	assert_eq(MatchPhaseOutConstraints.placement_checks(non_out).size(), 0,
		"a non-out restart was faulted")


func test_seeded_placement_obeyed_the_stage_bands() -> void:
	var rng := RandomNumberGenerator.new()
	var kinds := ["goal_kick", "corner", "throw_in"]
	for seed in range(1, SEEDS + 1):
		rng.seed = seed
		var kind: String = kinds[rng.randi_range(0, kinds.size() - 1)]
		var end := Vector2(rng.randf_range(-3.0, 108.0), rng.randf_range(-3.0, 71.0))
		var spot := Vector2(rng.randf_range(0.0, 105.0), rng.randf_range(0.0, 68.0))
		var elapsed := rng.randf_range(0.0, 1.2)
		var restart := {"type": kind, "pos": spot, "place_elapsed": elapsed,
			"out": {"end_pos": end, "end_z": rng.randf_range(0.0, 0.5)}}
		var state: Dictionary = MatchOutSheet.place_state(restart)
		var alpha := float(state["alpha"])
		assert_between(alpha, 0.0, 1.0, "seed %d alpha left its band" % seed)
		if elapsed < 0.75 - 0.001:
			assert_eq(state["pos"], end, "seed %d moved to the spot early" % seed)
		if elapsed >= 0.75 + 0.001:
			assert_eq(state["pos"], spot, "seed %d did not reach the spot" % seed)
		if elapsed < 1.0 - 0.001:
			assert_false(bool(state["placed"]),
				"seed %d was placed before 1.00 s" % seed)
		else:
			assert_true(bool(state["placed"]),
				"seed %d was not placed at 1.00 s" % seed)
			assert_almost_eq(alpha, 1.0, 0.001,
				"seed %d was not fully visible at 1.00 s" % seed)


func test_the_camera_stays_on_the_exit_then_glides_to_the_spot() -> void:
	var eng := _engine(7161)
	var facts := _placement_facts("throw_in")
	facts["end_pos"] = Vector2(30.0, 12.0)
	eng.ball.last_touch_team = int(facts["last_touch"])
	eng._start_restart("throw_in", 1, Vector2(30.0, 0.0), false, facts)
	var host := FakeCameraHost.new()
	host.engine = eng
	var camera := MatchCamera.new(host)
	var vp := Vector2(400.0, 300.0)
	camera.apply_fit({"zoom": 10.0, "offset": 0.0, "vp_px": vp, "hud_scale": 1.0,
		"design_vp": vp, "touch": false, "compact": true,
		"band": Rect2(24.0, 125.0, 352.0, 15.0)})
	camera.set_mode("follow")
	eng.restart["place_elapsed"] = 0.1
	camera.update_target()
	assert_eq(camera.aim, Vector2(30.0, 12.0),
		"the camera left the run-off during the fade-out")
	eng.restart["place_elapsed"] = 0.3
	camera.update_target()
	assert_eq(camera.aim, Vector2(30.0, 0.0),
		"the camera did not move to the restart spot during the hidden gap")
	eng._start_restart("free_kick", 0, Vector2(60.0, 34.0))
	camera.update_target()
	assert_eq(camera.aim, Vector2(60.0, 34.0),
		"a non-out restart did not point the camera at its spot")


func test_the_actor_layer_fades_and_clears_the_ball_trail() -> void:
	var eng := _engine(7162)
	var facts := _placement_facts("throw_in")
	eng.ball.last_touch_team = int(facts["last_touch"])
	eng._start_restart("throw_in", 1, Vector2(30.0, 0.0), false, facts)
	var layer := Node2D.new()
	layer.set_script(load("res://scripts/view/actor_layer.gd"))
	layer.engine = eng
	layer.last_ball_pos = Vector2(30.0, -2.5)
	add_child(layer)
	layer.ball_trail = [{"p": Vector2(30.0, -2.5), "z": 0.2}]
	eng.restart["place_elapsed"] = 0.1
	layer._process(0.1)
	assert_eq(layer.ball_trail.size(), 1,
		"the trail kept appending or cleared during the fade-out")
	eng.restart["place_elapsed"] = 0.5
	layer._process(0.1)
	assert_eq(layer.ball_trail.size(), 0,
		"the trail was not cleared in the hidden retrieval gap")
	eng.restart["place_elapsed"] = 0.875
	layer._process(0.1)
	assert_eq(layer.ball_trail.size(), 0,
		"the trail returned during the fade-in")
	eng.restart["place_elapsed"] = 1.0
	layer.ball_trail_t = 0.0
	layer._process(0.1)
	assert_eq(layer.ball_trail.size(), 1,
		"the trail did not return once the ball was placed")
	assert_eq(layer.ball_trail[0]["p"], eng.restart["pos"],
		"the settled trail was not on the restart spot")
	eng.restart["place_elapsed"] = 0.5
	layer.queue_redraw()
	await get_tree().process_frame
	eng.restart["place_elapsed"] = 0.125
	layer.queue_redraw()
	await get_tree().process_frame
	eng.restart["place_elapsed"] = 0.0
	layer.queue_redraw()
	await get_tree().process_frame
	layer.queue_free()


class FakeCameraHost:
	var engine = null
	var cam = null
	var hud_scale := 1.0
	var touch := false
	var fast_mode := false
	var skip_armed := false

	func get_viewport_rect() -> Rect2:
		return Rect2(0, 0, 400, 300)


func _half2_engine(seed_in: int) -> MatchEngine:
	var eng := _engine(seed_in)
	eng.half = 2
	eng.teams[0]["dir"] = -1
	eng.teams[1]["dir"] = 1
	eng.phase = "play"
	eng.restart = {}
	eng.out_of_play = false
	eng.out_state = {}
	eng.ball.owner_id = -1
	return eng


func test_the_out_oracle_faults_a_goal_line_exit_at_the_wrong_end() -> void:
	var eng := _half2_engine(7130)
	eng.ball.pos = Vector2(-0.2, 34.0)
	eng.ball.last_touch_team = 1
	eng._lock_out({"line": "goal_line", "axis": "x", "side": 105.0,
		"cross": Vector2(105.0, 34.0)}, 1)
	MatchPhaseConstraints.clear()
	var report := MatchPhaseConstraints.audit("out", eng)
	assert_true(_ids(report).has(MatchPhaseConstraints.ID_OUT_END),
		"a second-half exit locked to the opposite end slipped")


func test_the_out_oracle_faults_a_crossing_off_the_locked_line() -> void:
	var eng := _half2_engine(7131)
	eng.ball.pos = Vector2(-0.2, 34.0)
	eng.ball.last_touch_team = 1
	eng._lock_out({"line": "goal_line", "axis": "x", "side": 0.0,
		"cross": Vector2(105.0, 34.0)}, 1)
	MatchPhaseConstraints.clear()
	var report := MatchPhaseConstraints.audit("out", eng)
	assert_true(_ids(report).has(MatchPhaseConstraints.ID_OUT_END),
		"a crossing recorded on the far goal line slipped")


func test_the_out_oracle_faults_a_goal_line_restart_at_the_wrong_end() -> void:
	var eng := _half2_engine(7132)
	var facts := _throw_in_facts(3.0, 0.0)
	facts["line"] = "goal_line"
	facts["axis"] = "x"
	facts["side"] = 105.0
	facts["cross"] = Vector2(105.0, 10.0)
	facts["kind"] = "goal_kick"
	facts["team"] = 1
	facts["defender"] = 1
	facts["last_touch"] = 0
	eng.ball.last_touch_team = 0
	eng._start_restart("goal_kick", 1, Vector2(5.5, 34.0), false, facts)
	assert_true(_breach_ids().has(MatchPhaseConstraints.ID_OUT_END),
		"a second-half goal kick at the opposite end slipped")


func test_the_goal_line_oracle_faults_frame_and_miss_goal_mouth() -> void:
	var eng := _probe()
	for branch in ["frame", "miss"]:
		eng.goal_line_audit = {"cross": Vector2(eng.W * 0.5, 1.0),
			"verdict": "goal_mouth", "shot_branch": str(branch), "planned_goal": false}
		assert_true(_ids(MatchPhaseConstraints.audit("goal_line", eng))
			.has(MatchPhaseConstraints.ID_WOODWORK),
			"a %s branch scoring as goal mouth slipped" % branch)


func test_the_goal_line_oracle_faults_frame_bypass_and_mouth_leaks() -> void:
	var eng := _probe()
	eng.goal_line_audit = {
		"cross": Vector2(eng.W * 0.5 + eng.GOAL_W * 0.5 + 0.07, 1.0),
		"verdict": "post", "shot_branch": "planned", "planned_goal": true}
	assert_true(_ids(MatchPhaseConstraints.audit("goal_line", eng))
		.has(MatchPhaseConstraints.ID_WOODWORK),
		"a planned goal denied by the frame slipped")
	eng.goal_line_audit = {
		"cross": Vector2(eng.W * 0.5 + eng.GOAL_W * 0.5 + 0.07, 1.0),
		"verdict": "post", "shot_branch": "miss", "planned_goal": false}
	assert_true(_ids(MatchPhaseConstraints.audit("goal_line", eng))
		.has(MatchPhaseConstraints.ID_WOODWORK),
		"a miss branch consulting the frame slipped")
	eng.goal_line_audit = {
		"cross": Vector2(eng.W * 0.5 + eng.GOAL_W * 0.5 + 0.07, 1.0),
		"verdict": "out", "shot_branch": "frame", "planned_goal": false}
	assert_true(_ids(MatchPhaseConstraints.audit("goal_line", eng))
		.has(MatchPhaseConstraints.ID_WOODWORK),
		"a frame shot swallowed as out slipped")
	eng.goal_line_audit = {
		"cross": Vector2(eng.W * 0.5, 1.0),
		"verdict": "out", "shot_branch": "save", "planned_goal": false}
	assert_true(_ids(MatchPhaseConstraints.audit("goal_line", eng))
		.has(MatchPhaseConstraints.ID_WOODWORK),
		"a goal-mouth save crossing leaking to out slipped")


func test_the_goal_line_oracle_is_silent_for_clean_verdicts() -> void:
	var eng := _probe()
	var cases := [
		[Vector2(34.0, 1.0), "goal_mouth", "planned", true],
		[Vector2(34.0, 1.0), "goal_mouth", "save", false],
		[Vector2(34.0, 1.0), "goal_mouth", "", false],
		[Vector2(34.0, 1.0), "out", "frame", false],
		[Vector2(34.0, 1.0), "out", "miss", false],
		[Vector2(34.0 + 3.66 + 0.07, 1.0), "post", "frame", false],
		[Vector2(34.0, 2.49), "bar", "frame", false],
		[Vector2(34.0 + 3.66 + 0.07, 1.0), "post", "save", false],
		[Vector2(34.0 + 3.66 + 0.07, 1.0), "out", "miss", false],
		[Vector2(34.0 + 3.66 + 0.07, 1.0), "out", "planned", true],
	]
	for raw in cases:
		var row: Array = raw
		eng.goal_line_audit = {"cross": row[0], "verdict": row[1],
			"shot_branch": row[2], "planned_goal": row[3]}
		var ids := _ids(MatchPhaseConstraints.audit("goal_line", eng))
		assert_false(ids.has(MatchPhaseConstraints.ID_WOODWORK),
			"a clean %s/%s verdict reported %s" % [row[1], row[2], JSON.stringify(ids)])


func _clean_woodwork_audit(eng: MatchEngine) -> Dictionary:
	return {"goal_team": 1, "frame": "post", "goal_line": eng.L,
		"shot_branch": "frame", "planned_goal": false, "last_touch_team": 0,
		"credited": true, "incoming_vel": Vector2(-22.0, 0.0),
		"woodwork_before": 0, "woodwork_after": 1,
		"rebound_pos": Vector2(eng.L - 0.55, 34.0),
		"rebound_vel": Vector2(-22.0 * 0.55, 0.0),
		"shot_cleared": true, "ball_branch": "", "ball_planned_goal": false,
		"out_of_play": false}


func test_the_woodwork_oracle_faults_a_missing_credit_or_bad_rebound() -> void:
	var eng := _probe()
	eng.woodwork_audit = _clean_woodwork_audit(eng)
	assert_false(_ids(MatchPhaseConstraints.audit("woodwork", eng))
		.has(MatchPhaseConstraints.ID_WOODWORK),
		"a clean frame rebound reported a breach")
	eng.woodwork_audit = _clean_woodwork_audit(eng)
	eng.woodwork_audit["woodwork_after"] = 0
	assert_true(_ids(MatchPhaseConstraints.audit("woodwork", eng))
		.has(MatchPhaseConstraints.ID_WOODWORK),
		"a frame hit without its woodwork credit slipped")
	eng.woodwork_audit = _clean_woodwork_audit(eng)
	eng.woodwork_audit["rebound_pos"] = Vector2(eng.L + 0.55, 34.0)
	assert_true(_ids(MatchPhaseConstraints.audit("woodwork", eng))
		.has(MatchPhaseConstraints.ID_WOODWORK),
		"a rebound outside the goal line slipped")
	eng.woodwork_audit = _clean_woodwork_audit(eng)
	eng.woodwork_audit["rebound_vel"] = Vector2(22.0 * 0.55, 0.0)
	assert_true(_ids(MatchPhaseConstraints.audit("woodwork", eng))
		.has(MatchPhaseConstraints.ID_WOODWORK),
		"a rebound travelling back over the goal line slipped")
	eng.woodwork_audit = _clean_woodwork_audit(eng)
	eng.woodwork_audit["shot_cleared"] = false
	assert_true(_ids(MatchPhaseConstraints.audit("woodwork", eng))
		.has(MatchPhaseConstraints.ID_WOODWORK),
		"a rebound that kept the shot state slipped")
	eng.woodwork_audit = _clean_woodwork_audit(eng)
	eng.woodwork_audit["last_touch_team"] = 1
	eng.woodwork_audit["credited"] = false
	eng.woodwork_audit["woodwork_after"] = 0
	assert_false(_ids(MatchPhaseConstraints.audit("woodwork", eng))
		.has(MatchPhaseConstraints.ID_WOODWORK),
		"a defending last touch falling through reported a breach")
	eng.woodwork_audit["credited"] = true
	eng.woodwork_audit["woodwork_after"] = 1
	assert_true(_ids(MatchPhaseConstraints.audit("woodwork", eng))
		.has(MatchPhaseConstraints.ID_WOODWORK),
		"a defending last touch credited as woodwork slipped")


func test_a_second_half_goal_line_exit_locks_to_the_crossed_end() -> void:
	for last_touch in [0, 1]:
		var eng := _half2_engine(7133 + last_touch)
		eng.ball.pos = Vector2(-0.05, 34.0)
		eng.ball.vel = Vector2(-20.0, 0.0)
		eng.ball.z = 2.8
		eng.ball.vz = 0.0
		eng.ball.last_touch_team = last_touch
		eng.ball.last_touch_id = -1
		eng.ball.shot_team = 0
		eng.ball.shot_branch = "miss"
		eng.ball.planned_goal = false
		eng._check_rules()
		assert_true(eng.out_of_play, "the second-half over-the-bar shot was not out")
		var out: Dictionary = eng.out_state
		assert_eq(str(out.get("line", "")), "goal_line", "the exit left the wrong line")
		assert_almost_eq(float(out.get("side", -1.0)), 0.0, 0.01,
			"the second-half exit locked to the opposite end")
		assert_almost_eq((out.get("cross", Vector2.ZERO) as Vector2).x, 0.0, 0.01,
			"the locked crossing sat on the wrong line")
		assert_false(_breach_ids().has(MatchPhaseConstraints.ID_OUT_END),
			"a clean second-half exit reported %s" % JSON.stringify(_breach_ids()))
		var ticks := 0
		var lowest := 0.0
		while eng.out_of_play and ticks < 600:
			eng._ball_physics(1.0 / 60.0)
			eng._update_out(1.0 / 60.0)
			lowest = minf(lowest, eng.ball.pos.x)
			ticks += 1
		assert_lt(lowest, -0.2, "the ball did not run out behind the crossed line")
		assert_gte(lowest, -eng.OUT_RUNOFF_M - 0.01, "the ball ran past the 3 m runoff")
		var kind: String = "corner" if last_touch == 1 else "goal_kick"
		assert_eq(str(eng.restart["type"]), kind,
			"the second-half exit gave a %s" % str(eng.restart["type"]))
		var pos: Vector2 = eng.restart["pos"]
		if kind == "corner":
			assert_almost_eq(pos.x, 0.0, 0.01, "the second-half corner sat at the opposite end")
		else:
			assert_almost_eq(pos.x, 5.5, 0.01, "the second-half goal kick sat at the opposite end")


func test_a_frame_shot_rebounds_off_the_post_and_bar_in_both_halves() -> void:
	for half in [1, 2]:
		for band in ["post", "bar"]:
			MatchPhaseConstraints.clear()
			var eng := MatchEngine.new(7140 + half * 10 + (0 if band == "post" else 1))
			eng.phase = "play"
			eng.ball.owner_id = -1
			eng.half = half
			eng.teams[0]["dir"] = 1 if half == 1 else -1
			eng.teams[1]["dir"] = -1 if half == 1 else 1
			var goal: Vector2 = eng.target_goal_pos(0)
			var dir_out: float = signf(goal.x - eng.L * 0.5)
			var cross_y: float = eng.W * 0.5
			var cross_z: float = 1.0
			if band == "post":
				cross_y = eng.W * 0.5 + eng.GOAL_W * 0.5 + 0.07
			else:
				cross_z = eng.GOAL_H + 0.05
			var shooter = _outfield(eng, 0)
			eng.ball.pos = Vector2(goal.x + dir_out * 0.05, cross_y)
			eng.ball.vel = Vector2(dir_out * 22.0, 0.0)
			eng.ball.z = cross_z
			eng.ball.vz = 0.0
			eng.ball.last_touch_team = 0
			eng.ball.last_touch_id = shooter.id if shooter != null else -1
			eng.ball.shot_team = 0
			eng.ball.shot_branch = "frame"
			eng.ball.planned_goal = false
			eng.ball.shot_time = eng.clock
			eng._check_rules()
			assert_false(eng.out_of_play, "%s half %d frame shot went out" % [band, half])
			assert_eq(int(eng.stats[0]["woodwork"]), 1,
				"%s half %d frame hit was not credited" % [band, half])
			assert_lt((eng.ball.pos.x - goal.x) * dir_out, 0.0,
				"%s half %d rebound did not come back into play" % [band, half])
			assert_almost_eq(absf(eng.ball.pos.x - goal.x), 0.55, 0.02,
				"%s half %d rebound was not 0.55 m inside the line" % [band, half])
			assert_gt(eng.ball.vel.x * -dir_out, 0.0,
				"%s half %d rebound did not travel inward" % [band, half])
			assert_eq(str(eng.ball.shot_branch), "",
				"%s half %d rebound kept the shot branch" % [band, half])
			assert_eq(int(eng.ball.shot_team), -1,
				"%s half %d rebound kept the shot team" % [band, half])
			assert_false(_breach_ids().has(MatchPhaseConstraints.ID_WOODWORK),
				"%s half %d woodwork reported %s" % [band, half, JSON.stringify(_breach_ids())])


func test_a_frame_branch_never_scores_in_the_mouth_and_a_miss_band_leaves_out() -> void:
	for half in [1, 2]:
		MatchPhaseConstraints.clear()
		var eng := MatchEngine.new(7160 + half)
		eng.phase = "play"
		eng.ball.owner_id = -1
		eng.half = half
		eng.teams[0]["dir"] = 1 if half == 1 else -1
		eng.teams[1]["dir"] = -1 if half == 1 else 1
		var goal: Vector2 = eng.target_goal_pos(0)
		var dir_out: float = signf(goal.x - eng.L * 0.5)
		eng.ball.pos = Vector2(goal.x + dir_out * 0.05, eng.W * 0.5)
		eng.ball.vel = Vector2(dir_out * 22.0, 0.0)
		eng.ball.z = 1.0
		eng.ball.vz = 0.0
		eng.ball.last_touch_team = 0
		eng.ball.last_touch_id = _outfield(eng, 0).id
		eng.ball.shot_team = 0
		eng.ball.shot_branch = "frame"
		eng.ball.planned_goal = false
		eng._check_rules()
		assert_eq(int(eng.score[0]), 0, "half %d leaked a frame shot goal" % half)
		assert_true(eng.out_of_play, "half %d frame shot in the mouth was not out" % half)
		assert_eq(int(eng.stats[0]["woodwork"]), 0,
			"half %d credited a frame shot inside the mouth" % half)
		MatchPhaseConstraints.clear()
		var miss := MatchEngine.new(7170 + half)
		miss.phase = "play"
		miss.ball.owner_id = -1
		miss.half = half
		miss.teams[0]["dir"] = 1 if half == 1 else -1
		miss.teams[1]["dir"] = -1 if half == 1 else 1
		var mgoal: Vector2 = miss.target_goal_pos(0)
		var mdir: float = signf(mgoal.x - miss.L * 0.5)
		miss.ball.pos = Vector2(mgoal.x + mdir * 0.05, miss.W * 0.5)
		miss.ball.vel = Vector2(mdir * 22.0, 0.0)
		miss.ball.z = miss.GOAL_H + 0.05
		miss.ball.vz = 0.0
		miss.ball.last_touch_team = 0
		miss.ball.last_touch_id = _outfield(miss, 0).id
		miss.ball.shot_team = 0
		miss.ball.shot_branch = "miss"
		miss.ball.planned_goal = false
		miss._check_rules()
		assert_eq(int(miss.stats[0]["woodwork"]), 0,
			"half %d credited a miss branch as woodwork" % half)
		assert_true(miss.out_of_play, "half %d miss in the bar band was not out" % half)
		assert_eq(int(miss.score[0]), 0, "half %d miss branch scored" % half)


func test_seeded_over_the_bar_exits_lock_the_crossed_end_in_both_halves() -> void:
	for half in [1, 2]:
		for seed_in in range(1, 25):
			MatchPhaseConstraints.clear()
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_in
			var eng := _probe()
			eng.half = half
			eng.teams[0]["dir"] = 1 if half == 1 else -1
			eng.teams[1]["dir"] = -1 if half == 1 else 1
			var side := rng.randi_range(0, 1)
			var goal_line: float = 0.0 if side == 0 else eng.L
			var dir_out: float = -1.0 if side == 0 else 1.0
			var cross_y: float = eng.W * 0.5 \
				+ rng.randf_range(-eng.GOAL_W * 0.5, eng.GOAL_W * 0.5)
			eng.ball.pos = Vector2(goal_line + dir_out * rng.randf_range(0.02, 0.08), cross_y)
			eng.ball.vel = Vector2(dir_out * rng.randf_range(12.0, 30.0), rng.randf_range(-4.0, 4.0))
			eng.ball.z = eng.GOAL_H + rng.randf_range(0.18, 1.2)
			eng.ball.vz = 0.0
			eng.ball.last_touch_team = rng.randi_range(0, 1)
			eng.ball.last_touch_id = -1
			eng.ball.shot_team = 0
			eng.ball.shot_branch = "miss"
			eng.ball.planned_goal = false
			eng._check_rules()
			assert_true(eng.out_of_play,
				"half %d seed %d over-the-bar exit was not locked" % [half, seed_in])
			var out: Dictionary = eng.out_state
			assert_eq(str(out.get("line", "")), "goal_line",
				"half %d seed %d exit left the wrong line" % [half, seed_in])
			var defender: int = eng.defending_team(eng.ball.pos)
			assert_almost_eq(float(out.get("side", -9.0)), eng.own_goal_pos(defender).x, 0.01,
				"half %d seed %d exit locked to the opposite end" % [half, seed_in])
			assert_false(_breach_ids().has(MatchPhaseConstraints.ID_OUT_END),
				"half %d seed %d exit reported %s" % [half, seed_in, JSON.stringify(_breach_ids())])
			var ticks := 0
			while eng.out_of_play and ticks < 600:
				eng._ball_physics(1.0 / 60.0)
				eng._update_out(1.0 / 60.0)
				ticks += 1
			assert_false(eng.restart.is_empty(),
				"half %d seed %d never reached a restart" % [half, seed_in])
			var pos: Vector2 = eng.restart["pos"]
			if str(eng.restart["type"]) == "corner":
				assert_almost_eq(pos.x, goal_line, 0.01,
					"half %d seed %d corner sat at the wrong end" % [half, seed_in])
			else:
				assert_almost_eq(absf(pos.x - goal_line), 5.5, 0.01,
					"half %d seed %d goal kick sat at the wrong end" % [half, seed_in])


func _out_facts(kind: String, team: int, last_touch: int, cross: Vector2,
		side: float, distance: float, speed: float) -> Dictionary:
	var goal_line: bool = kind != "throw_in"
	return {"line": "goal_line" if goal_line else "touchline",
		"axis": "x" if goal_line else "y",
		"side": side, "cross": cross, "kind": kind, "team": team, "defender": -1,
		"last_touch": last_touch, "possession": team, "loose": false,
		"distance": distance, "speed": speed, "spot": Vector2.ZERO}


func test_the_oracle_stays_off_unless_enabled() -> void:
	MatchPhaseConstraints.enabled = false
	MatchPhaseConstraints.clear()
	var eng := MatchEngine.new(17)
	eng.score = [3, 0]
	var report := MatchPhaseConstraints.audit("tick", eng)
	assert_true(bool(report.get("skipped", false)), "the oracle ran without being enabled")
	assert_eq(MatchPhaseConstraints.breaches().size(), 0, "a skipped audit logged a breach")
	MatchPhaseConstraints.enabled = true


func test_the_one_switch_arms_the_offside_sub_state() -> void:
	MatchPhaseConstraints.enabled = false
	MatchPhaseConstraints.clear()
	MatchPhaseOffside.clear()
	assert_false(MatchPhaseOffside.enabled, "the offside sub-state was armed while the domain was off")
	var eng := MatchEngine.new(7109)
	var flagged = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			flagged = p
			break
	flagged.offside_flag = true
	eng.offside_phase_team = 0
	eng.offside_phase_team = -1
	eng.offside_active = false
	var quiet := MatchPhaseOffside.audit(eng, "whistle", {"reason": "play", "player": flagged.id})
	assert_true(quiet.is_empty(), "the offside sub-state ran while the domain was off")
	MatchPhaseConstraints.enabled = true
	assert_true(MatchPhaseOffside.enabled, "tier A did not arm the offside sub-state")
	flagged.offside_flag = true
	MatchPhaseOffside.audit(eng, "whistle", {"reason": "play", "player": flagged.id})
	assert_true(MatchPhaseOffside.breaches().size() > 0,
		"tier A enabled the domain but the offside sub-state stayed silent")
	assert_eq(MatchPhaseOffside.breaches()[0]["id"], MatchPhaseOffside.ID_ONE_WHISTLE,
		"the armed sub-state reported the wrong fact")
	MatchPhaseOffside.clear()


func test_a_whistle_without_a_defined_involvement_trips_the_involvement_fact() -> void:
	MatchPhaseConstraints.enabled = true
	MatchPhaseOffside.clear()
	var eng := MatchEngine.new(7110)
	var p = null
	for q in eng.players:
		if q.team == 0 and not q.is_gk:
			p = q
			break
	eng.restart = {"type": "free_kick", "team": 1, "indirect": true}
	MatchPhaseOffside.audit(eng, "whistle", {"reason": "", "player": p.id})
	var ids: Array = []
	for item in MatchPhaseOffside.breaches():
		ids.append(str(item["id"]))
	assert_true(ids.has(MatchPhaseOffside.ID_INVOLVEMENT),
		"a whistle with no involvement did not trip C-PHASE-08")
	MatchPhaseOffside.clear()


func test_a_whistle_leaves_one_indirect_free_kick_to_the_other_side() -> void:
	MatchPhaseConstraints.enabled = true
	MatchPhaseOffside.clear()
	var eng := MatchEngine.new(7111)
	var p = null
	for q in eng.players:
		if q.team == 0 and not q.is_gk:
			p = q
			break
	eng.restart = {"type": "throw_in", "team": 0, "indirect": false}
	MatchPhaseOffside.audit(eng, "whistle", {"reason": "challenge", "player": p.id})
	var ids: Array = []
	for item in MatchPhaseOffside.breaches():
		ids.append(str(item["id"]))
	assert_true(ids.has(MatchPhaseOffside.ID_ONE_WHISTLE),
		"a whistle that left a throw-in to the offending side did not trip C-PHASE-11")
	MatchPhaseOffside.clear()


func test_a_block_keeps_the_offside_phase() -> void:
	MatchPhaseConstraints.enabled = true
	MatchPhaseOffside.clear()
	var eng := MatchEngine.new(7112)
	var runner = null
	for q in eng.players:
		if q.team == 0 and not q.is_gk:
			runner = q
			break
	runner.offside_flag = true
	eng.offside_phase_team = 0
	MatchPhaseOffside.audit(eng, "keep", eng.offside_snapshot())
	assert_eq(MatchPhaseOffside.breaches().size(), 0,
		"a clean block reset the offside phase: %s" % JSON.stringify(MatchPhaseOffside.breaches()))
	eng.offside_phase_team = -1
	MatchPhaseOffside.audit(eng, "keep", {"phase_team": 0, "flags": [int(runner.id)]})
	var ids: Array = []
	for item in MatchPhaseOffside.breaches():
		ids.append(str(item["id"]))
	assert_true(ids.has(MatchPhaseOffside.ID_RESET),
		"a block that reset the phase did not trip C-PHASE-09")
	MatchPhaseOffside.clear()


func test_a_direct_restart_never_opens_an_offside_phase() -> void:
	MatchPhaseConstraints.enabled = true
	MatchPhaseOffside.clear()
	var eng := MatchEngine.new(7115)
	var before: int = int(eng.offside_phases)
	MatchPhaseOffside.audit(eng, "exempt", {"kind": "throw_in", "phases": before})
	assert_eq(MatchPhaseOffside.breaches().size(), 0,
		"a throw-in that opened no phase was faulted")
	eng.offside_phases = before + 1
	MatchPhaseOffside.audit(eng, "exempt", {"kind": "corner", "phases": before})
	var ids: Array = []
	for item in MatchPhaseOffside.breaches():
		ids.append(str(item["id"]))
	assert_true(ids.has(MatchPhaseOffside.ID_RESTART),
		"a corner that opened an offside phase did not trip C-PHASE-10")
	MatchPhaseOffside.clear()


func test_a_kept_snapshot_is_empty_without_an_active_phase() -> void:
	MatchPhaseOffside.enabled = true
	var eng := _offside_engine(6004)
	assert_eq(eng.offside_keep_snapshot(), {}, "a cleared phase kept a snapshot")
	var runner = _outfield(eng, 0)
	runner.offside_flag = true
	eng.offside_phase_team = 0
	var kept: Dictionary = eng.offside_keep_snapshot()
	assert_eq(int(kept.get("phase_team", -1)), 0, "the kept snapshot lost its phase team")
	assert_true((kept.get("flags", []) as Array).has(int(runner.id)),
		"the kept snapshot lost a flagged runner")
	eng._clear_offside()
	assert_false(runner.offside_flag, "clear left a runner flagged")
	assert_eq(eng.offside_phase_team, -1, "clear left the phase team behind")
	MatchPhaseOffside.enabled = false


func _offside_engine(seed_in: int = 61) -> MatchEngine:
	var eng := MatchEngine.new(seed_in)
	eng.phase = "play"
	eng.restart = {}
	eng.ball.owner_id = -1
	eng.offside_phase_team = -1
	eng.offside_active = false
	eng.offside_phases = 0
	eng.offside_whistles = 0
	for p in eng.players:
		p.offside_flag = false
	return eng


func _outfield(eng, t: int):
	for p in eng.players:
		if p.team == t and not p.is_gk:
			return p
	return null


func _events(eng, kind: String) -> int:
	var n := 0
	for e in eng.events:
		if str(e.get("type", "")) == kind:
			n += 1
	return n


func _line_beat(eng) -> void:
	for p in eng.players:
		if p.team == 1:
			p.pos = Vector2(70.0 + float(p.id % 5), 30.0 + float(p.id % 7))


func test_position_needs_halfway_ball_and_second_last() -> void:
	var eng := _offside_engine(6001)
	var passer = _outfield(eng, 0)
	var runner = _outfield(eng, 0)
	for p in eng.players:
		if p.team == 0 and p.id != passer.id and not p.is_gk:
			runner = p
			break
	passer.pos = Vector2(60.0, 34.0)
	eng.ball.pos = passer.pos
	_beat_second_last(eng)
	runner.pos = Vector2(100.0, 34.0)
	eng._mark_offside_at_kick(passer)
	assert_true(runner.offside_flag, "a runner past the line in the opponents' half was not flagged")
	runner.pos = Vector2(40.0, 34.0)
	eng._mark_offside_at_kick(passer)
	assert_false(runner.offside_flag, "a runner in his own half was flagged")
	eng.ball.pos = Vector2(95.0, 34.0)
	runner.pos = Vector2(95.0, 34.0)
	eng._mark_offside_at_kick(passer)
	assert_false(runner.offside_flag, "a runner level with the ball was flagged")


func _beat_second_last(eng) -> void:
	var gk_last := false
	for p in eng.players:
		if p.team == 1:
			p.pos = Vector2(72.0, 34.0)
			gk_last = p.is_gk


func test_a_defender_past_the_ball_is_the_second_last() -> void:
	var eng := _offside_engine(6002)
	var passer = _outfield(eng, 0)
	var runner = _outfield(eng, 0)
	for p in eng.players:
		if p.team == 0 and p.id != passer.id and not p.is_gk:
			runner = p
			break
	passer.pos = Vector2(60.0, 34.0)
	eng.ball.pos = passer.pos
	for p in eng.players:
		if p.team == 1:
			p.pos = Vector2(80.0, 34.0)
	runner.pos = Vector2(75.0, 34.0)
	eng._mark_offside_at_kick(passer)
	assert_false(runner.offside_flag, "a runner behind the second-last defender was flagged")


func test_position_alone_never_whistles() -> void:
	var eng := _offside_engine(6003)
	MatchPhaseConstraints.enabled = true
	MatchPhaseOffside.clear()
	var p = _outfield(eng, 0)
	p.offside_flag = true
	eng.offside_phase_team = 0
	for q in eng.players:
		if q.team == 1:
			q.pos = Vector2(10.0, 10.0)
	eng.ball.owner_id = -1
	eng.ball.pos = Vector2(30.0, 34.0)
	eng.ball.vel = Vector2.ZERO
	eng._check_offside_involvement()
	assert_eq(_events(eng, "offside"), 0, "a flagged player who did nothing was whistled")
	assert_true(p.offside_flag, "the idle player lost his flag")
	MatchPhaseConstraints.enabled = false


func test_a_challenge_on_the_carrier_whistles_and_names_him() -> void:
	var eng := _offside_engine(6004)
	var carrier = _outfield(eng, 1)
	var flagged = _outfield(eng, 0)
	carrier.pos = Vector2(90.0, 34.0)
	flagged.pos = carrier.pos + Vector2(-1.2, 0.0)
	flagged.vel = Vector2(3.0, 0.0)
	flagged.offside_flag = true
	eng.offside_phase_team = 0
	eng.offside_active = true
	eng.ball.owner_id = carrier.id
	eng.ball.pos = carrier.pos
	eng._check_offside_involvement()
	assert_eq(_events(eng, "offside"), 1, "a challenge by a flagged player drew no whistle")
	assert_eq(str(eng.restart["type"]), "free_kick", "the offside did not earn a free kick")
	assert_eq(int(eng.restart["team"]), 1, "the offside free kick went to the wrong side")
	assert_true(bool(eng.restart.get("indirect", false)), "the offside free kick was not indirect")
	assert_eq(int(eng.stats[0]["offsides"]), 1, "the offside was not counted for the side")
	assert_eq(int(flagged.stats["offsides"]), 1, "the offside was not counted for the player")


func test_a_rebound_from_a_save_stays_live() -> void:
	var eng := _offside_engine(6005)
	var flagged = _outfield(eng, 0)
	flagged.offside_flag = true
	eng.offside_phase_team = 0
	var gk = eng._gk_of(1)
	gk.cooldown = 0.2
	eng.ball.shot_team = 0
	eng.ball.last_touch_team = 1
	eng.ball.pos = gk.pos + Vector2(2.0, 0.0)
	eng.ball.vel = Vector2(-4.0, 0.0)
	eng._ball_interactions(0.016)
	assert_true(flagged.offside_flag, "a save reset the offside phase")


func test_a_save_keeps_the_phase_under_tier_a() -> void:
	var eng := _offside_engine(6005)
	MatchPhaseConstraints.enabled = true
	MatchPhaseOffside.clear()
	var flagged = _outfield(eng, 0)
	flagged.offside_flag = true
	eng.offside_phase_team = 0
	var gk = eng._gk_of(1)
	gk.cooldown = 0.0
	eng.ball.shot_team = 0
	eng.ball.last_touch_team = 1
	eng.ball.pos = gk.pos + Vector2(1.2, 0.0)
	eng.ball.vel = Vector2(-4.0, 0.0)
	eng._gk_claim(gk, 1.2)
	assert_true(flagged.offside_flag, "the keeper's save dropped the flag")
	assert_eq(eng.offside_phase_team, 0, "the keeper's save closed the phase")
	assert_eq(MatchPhaseOffside.breaches().size(), 0,
		"tier A faulted a save: %s" % JSON.stringify(MatchPhaseOffside.breaches()))
	MatchPhaseOffside.clear()
	MatchPhaseConstraints.enabled = false


func test_a_block_keeps_the_phase_under_tier_a() -> void:
	var eng := _offside_engine(6005)
	MatchPhaseConstraints.enabled = true
	MatchPhaseOffside.clear()
	var flagged = _outfield(eng, 0)
	flagged.offside_flag = true
	eng.offside_phase_team = 0
	var blocker = _outfield(eng, 1)
	blocker.pos = Vector2(80.0, 34.0)
	blocker.cooldown = 0.0
	eng.ball.shot_team = 0
	eng.ball.shot_time = eng.clock
	eng.ball.last_touch_team = 0
	eng.ball.pos = blocker.pos + Vector2(0.6, 0.0)
	eng.ball.vel = Vector2(-20.0, 0.0)
	eng.ball.z = 0.4
	eng._ball_interactions(0.016)
	assert_true(flagged.offside_flag, "the block dropped the flag")
	assert_eq(eng.offside_phase_team, 0, "the block closed the phase")
	assert_eq(MatchPhaseOffside.breaches().size(), 0,
		"tier A faulted a block: %s" % JSON.stringify(MatchPhaseOffside.breaches()))
	MatchPhaseOffside.clear()
	MatchPhaseConstraints.enabled = false


func test_a_defender_claim_clears_the_phase() -> void:
	var eng := _offside_engine(6006)
	var attacker = _outfield(eng, 0)
	var defender = _outfield(eng, 1)
	attacker.offside_flag = true
	eng.offside_phase_team = 0
	eng.ball.last_touch_team = 0
	defender.pos = Vector2(60.0, 34.0)
	eng.ball.pos = defender.pos
	eng._claim_ball(defender)
	assert_false(attacker.offside_flag, "a defender's deliberate play did not reset the phase")
	assert_eq(eng.offside_phase_team, -1, "the phase team survived a defender's claim")


func test_an_attacker_claim_keeps_the_phase() -> void:
	var eng := _offside_engine(6007)
	var attacker = _outfield(eng, 0)
	attacker.offside_flag = false
	eng.offside_phase_team = 0
	eng.ball.last_touch_team = 0
	attacker.pos = Vector2(60.0, 34.0)
	eng.ball.pos = attacker.pos
	eng._claim_ball(attacker)
	assert_eq(eng.offside_phase_team, 0, "an onside teammate's claim wrongly reset the phase")


func test_a_goal_kick_throw_in_and_corner_are_exempt() -> void:
	for pair in [["goal_kick", 0], ["throw_in", 1], ["corner", 1]]:
		var eng := _offside_engine(6010)
		var team: int = int(pair[1])
		eng._start_restart(str(pair[0]), team, Vector2(5.5 if team == 0 else 100.0, 34.0))
		eng._execute_restart()
		assert_eq(eng.offside_phase_team, -1, "a %s opened a new offside phase" % pair[0])
		for p in eng.players:
			assert_false(p.offside_flag, "a %s flagged a player" % pair[0])


func test_a_kick_off_and_free_kick_use_the_test() -> void:
	for pair in [["kickoff", 0], ["free_kick", 1]]:
		var eng := _offside_engine(6015)
		var team: int = int(pair[1])
		var spot := Vector2(52.5, 34.0)
		if str(pair[0]) == "free_kick":
			spot = Vector2(60.0 if team == 0 else 45.0, 34.0)
		eng._start_restart(str(pair[0]), team, spot)
		eng._execute_restart()
		assert_eq(eng.offside_phase_team, team,
			"a %s did not run the offside test for the kicking side" % pair[0])


func test_one_whistle_counts_once_and_clears_every_flag() -> void:
	var eng := _offside_engine(6016)
	var carrier = _outfield(eng, 1)
	var flagged = _outfield(eng, 0)
	carrier.pos = Vector2(90.0, 34.0)
	flagged.pos = carrier.pos + Vector2(-1.0, 0.0)
	flagged.vel = Vector2(4.0, 0.0)
	flagged.offside_flag = true
	eng.offside_phase_team = 0
	eng.offside_active = true
	eng.offside_whistles = 0
	eng.ball.owner_id = carrier.id
	eng.ball.pos = carrier.pos
	eng._check_offside_involvement()
	assert_eq(eng.offside_whistles, 1, "the phase drew more than one whistle")
	eng._check_offside_involvement()
	assert_eq(eng.offside_whistles, 1, "a second tick drew a second whistle")
	assert_eq(int(eng.stats[0]["offsides"]), 1, "the offside was counted twice")
	assert_eq(int(flagged.stats["offsides"]), 1, "the player offside was counted twice")


func test_the_offside_event_names_the_player() -> void:
	var eng := _offside_engine(6018)
	var flagged = _outfield(eng, 0)
	flagged.offside_flag = true
	flagged.pos = Vector2(90.0, 34.0)
	eng.ball.pos = flagged.pos
	eng.ball.vel = Vector2(2.0, 0.0)
	eng._try_control(flagged, 0.4)
	var named := ""
	for e in eng.events:
		if str(e.get("type", "")) == "offside":
			named = str(e.get("player", ""))
	assert_eq(named, flagged.name, "the offside event did not name the player")


func test_the_oracle_is_silent_for_a_clean_marked_phase() -> void:
	var eng := _offside_engine(6020)
	MatchPhaseConstraints.enabled = true
	MatchPhaseOffside.clear()
	var passer = _outfield(eng, 0)
	var runner = _outfield(eng, 0)
	for p in eng.players:
		if p.team == 0 and p.id != passer.id and not p.is_gk:
			runner = p
			break
	passer.pos = Vector2(60.0, 34.0)
	eng.ball.pos = passer.pos
	_beat_second_last(eng)
	runner.pos = Vector2(100.0, 34.0)
	eng._mark_offside_at_kick(passer)
	assert_true(runner.offside_flag, "the phase did not flag the runner")
	assert_eq(MatchPhaseOffside.breaches().size(), 0,
		"the oracle faulted a clean marked phase: %s" % JSON.stringify(MatchPhaseOffside.breaches()))
	MatchPhaseConstraints.enabled = false


func test_the_oracle_faults_a_flag_that_does_not_match_position() -> void:
	var eng := _offside_engine(6021)
	MatchPhaseConstraints.enabled = true
	MatchPhaseOffside.clear()
	var passer = _outfield(eng, 0)
	var runner = _outfield(eng, 0)
	for p in eng.players:
		if p.team == 0 and p.id != passer.id and not p.is_gk:
			runner = p
			break
	passer.pos = Vector2(60.0, 34.0)
	eng.ball.pos = passer.pos
	_beat_second_last(eng)
	runner.pos = Vector2(40.0, 34.0)
	runner.offside_flag = true
	eng.offside_phase_team = 0
	MatchPhaseOffside.audit(eng, "mark", {"kicker": passer.id})
	assert_true(_offside_breach_ids().has(MatchPhaseOffside.ID_POSITION),
		"a flag against an onside position slipped")
	MatchPhaseConstraints.enabled = false


func _offside_breach_ids() -> Array:
	var out: Array = []
	for item in MatchPhaseOffside.breaches():
		out.append(str(item.get("id", "")))
	return out


func test_the_oracle_faults_a_flag_kept_after_the_whistle() -> void:
	var eng := _offside_engine(6022)
	MatchPhaseConstraints.enabled = true
	MatchPhaseOffside.clear()
	var p = _outfield(eng, 0)
	p.offside_flag = true
	MatchPhaseOffside.audit(eng, "whistle")
	MatchPhaseOffside.audit(eng, "restart", {"kind": "free_kick"})
	assert_true(_offside_breach_ids().has(MatchPhaseOffside.ID_ONE_WHISTLE),
		"a kept flag after the whistle slipped")
	assert_true(_offside_breach_ids().has(MatchPhaseOffside.ID_RESTART),
		"a kept flag into a restart slipped")
	MatchPhaseConstraints.enabled = false


func test_the_oracle_faults_a_claim_that_kept_the_phase() -> void:
	var eng := _offside_engine(6023)
	MatchPhaseConstraints.enabled = true
	MatchPhaseOffside.clear()
	var defender = _outfield(eng, 1)
	eng.offside_phase_team = 0
	MatchPhaseOffside.audit(eng, "claim", {"claimant": defender.id, "phase_team": 0})
	assert_true(_offside_breach_ids().has(MatchPhaseOffside.ID_RESET),
		"a defender's claim that kept the phase slipped")
	MatchPhaseConstraints.enabled = false


func test_the_offside_oracle_is_off_unless_enabled() -> void:
	var eng := _offside_engine(6024)
	MatchPhaseConstraints.enabled = false
	MatchPhaseOffside.clear()
	var p = _outfield(eng, 0)
	p.offside_flag = true
	var found := MatchPhaseOffside.audit(eng, "whistle")
	assert_true(found.is_empty(), "the oracle ran while switched off")


func test_an_obstructed_sight_line_whistles() -> void:
	var eng := _offside_engine(6025)
	var keeper = eng._gk_of(1)
	var flagged = _outfield(eng, 0)
	keeper.pos = Vector2(102.0, 34.0)
	eng.ball.pos = Vector2(92.0, 34.0)
	flagged.pos = Vector2(97.0, 34.0)
	flagged.offside_flag = true
	eng.offside_phase_team = 0
	eng.offside_active = true
	eng.ball.owner_id = -1
	eng._check_offside_involvement()
	assert_eq(_events(eng, "offside"), 1, "an obstructed sight line drew no whistle")


func test_a_blocked_defender_run_whistles() -> void:
	var eng := _offside_engine(6026)
	var flagged = _outfield(eng, 0)
	var defender = _outfield(eng, 1)
	flagged.pos = Vector2(92.0, 34.0)
	defender.pos = Vector2(92.6, 34.0)
	defender.target = Vector2(98.0, 34.0)
	eng.ball.pos = Vector2(98.0, 34.0)
	flagged.offside_flag = true
	eng.offside_phase_team = 0
	eng.offside_active = true
	eng.ball.owner_id = -1
	eng._check_offside_involvement()
	assert_eq(_events(eng, "offside"), 1, "a blocked defender run drew no whistle")


func test_a_flagged_header_whistles_before_it_resolves() -> void:
	var eng := _offside_engine(6027)
	var flagged = _outfield(eng, 0)
	flagged.offside_flag = true
	flagged.pos = Vector2(90.0, 34.0)
	eng.ball.pos = flagged.pos
	eng.ball.last_touch_team = 0
	eng._header(flagged)
	assert_eq(_events(eng, "offside"), 1, "a flagged header was not called offside")


func test_segment_helpers_handle_degenerate_points() -> void:
	var eng := _offside_engine(6028)
	var p = Vector2(3.0, 4.0)
	assert_eq(eng._segment_distance(p, p, p), 0.0, "a zero-length segment lost its point")
	assert_false(eng._on_segment(p, p, p), "a zero-length segment reported an interior")
	assert_eq(eng._closing_speed(eng.players[0], eng.players[0]), 0.0,
		"the closing speed of a body with itself was not zero")


func test_goal_credit_facts_are_empty_without_a_goal() -> void:
	var eng := _engine(2001)
	assert_eq(MatchPhaseGoalChecks.engine_facts(eng).size(), 0,
		"an engine with no goal invented credit facts")
	assert_eq(MatchPhaseGoalChecks.step_facts({"goal": false}, 0, 0).size(), 0,
		"a step without a goal invented credit facts")


func test_goal_credit_facts_name_the_helper_from_the_last_touch() -> void:
	var eng := _engine(2002)
	var taker = _outfield(eng, 0)
	var helper = _outfield(eng, 0)
	eng.ball.last_touch_id = taker.id
	eng.ball.last_touch_team = 0
	(eng.ball.last_touch_by_team as Array)[0] = helper.id
	(eng.ball.last_touch_time_by_team as Array)[0] = eng.clock - 3.0
	eng.ball.assist_id = helper.id
	eng.ball.assist_time = eng.clock - 3.0
	eng.last_goal = {"team": 0, "conceded_by": 1, "assist_key": str(helper.key)}
	var facts := MatchPhaseGoalChecks.engine_facts(eng)
	assert_eq(int(facts.get("helper_team", -1)), 0, "the helper left the scoring side")
	assert_true(float(facts.get("helper_age", 99.0)) < MatchPhaseGoalChecks.ASSIST_WINDOW,
		"the helper aged outside the window")


func test_goal_credit_facts_average_an_own_goal_helper_on_the_scoring_side() -> void:
	var eng := _engine(2003)
	var defender = _outfield(eng, 1)
	var helper = _outfield(eng, 0)
	eng.ball.last_touch_id = defender.id
	eng.ball.last_touch_team = 1
	(eng.ball.last_touch_by_team as Array)[0] = helper.id
	(eng.ball.last_touch_time_by_team as Array)[0] = eng.clock - 4.0
	eng.last_goal = {"team": 0, "conceded_by": 1, "own_goal": true, "assist_key": str(helper.key)}
	var facts := MatchPhaseGoalChecks.engine_facts(eng)
	assert_eq(int(facts.get("scorer_team", -1)), 1, "the own-goal scorer left the conceding side")
	assert_eq(int(facts.get("helper_team", -1)), 0, "the own-goal helper left the scoring side")
	assert_true(float(facts.get("helper_age", 99.0)) < MatchPhaseGoalChecks.ASSIST_WINDOW,
		"the own-goal helper aged outside the window")


func test_goal_credit_rejects_a_goal_that_names_one_side_twice() -> void:
	var found := MatchPhaseGoalChecks.credit(
		{"scoring": 0, "conceding": 0, "phase": "goal"}, {})
	assert_eq(found.size(), 1, "a goal with one side took the credit")
	assert_eq(str(found[0].get("id", "")), MatchPhaseGoalChecks.ID_GOAL_CREDIT,
		"the credit breach lost its id")


func test_goal_credit_rejects_a_flag_that_disagrees_with_the_touch() -> void:
	var found := MatchPhaseGoalChecks.credit(
		{"scoring": 0, "conceding": 1, "own_goal": true, "last_touch_team": 0,
		"scorer_team": 0, "phase": "goal"}, {})
	assert_eq(found.size(), 2, "a contrary own-goal flag passed one check")
	assert_eq(str(found[0].get("detail", "")), "the own-goal flag does not follow the last touch",
		"the flag breach kept the wrong message")


func test_goal_credit_rejects_an_own_goal_from_the_wrong_side() -> void:
	var found := MatchPhaseGoalChecks.credit(
		{"scoring": 0, "conceding": 1, "own_goal": true, "last_touch_team": 1,
		"scorer_team": 0, "phase": "goal"}, {})
	assert_eq(found.size(), 1, "an own goal from the scoring side passed")
	assert_eq(str(found[0].get("detail", "")), "an own goal names a scorer on the side that gained it",
		"the own-goal side breach kept the wrong message")


func test_goal_credit_rejects_a_goal_that_did_not_stop_play() -> void:
	var found := MatchPhaseGoalChecks.credit(
		{"scoring": 0, "conceding": 1, "last_touch_team": 0, "scorer_team": 0,
		"phase": "open_play"}, {})
	assert_eq(found.size(), 1, "a goal in open play passed")
	assert_eq(str(found[0].get("detail", "")), "a goal did not stop play",
		"the phase breach kept the wrong message")


func test_goal_credit_rejects_a_helper_on_the_wrong_side() -> void:
	var found := MatchPhaseGoalChecks.credit(
		{"scoring": 0, "conceding": 1, "last_touch_team": 0, "scorer_team": 0,
		"helper_team": 1, "phase": "goal"}, {})
	assert_eq(found.size(), 1, "a helper from the other side passed")
	assert_eq(str(found[0].get("detail", "")), "a goal helper belongs to the side that did not score",
		"the helper-side breach kept the wrong message")


func test_goal_credit_rejects_the_scorer_as_his_own_helper() -> void:
	var found := MatchPhaseGoalChecks.credit(
		{"scoring": 0, "conceding": 1, "last_touch_team": 0, "scorer_team": 0,
		"helper_team": 0, "helper_is_scorer": true, "phase": "goal"}, {})
	assert_eq(found.size(), 1, "the scorer assisted himself")
	assert_eq(str(found[0].get("detail", "")), "the goal helper is the scorer",
		"the self-assist breach kept the wrong message")


func test_goal_credit_rejects_a_helper_outside_the_window() -> void:
	var found := MatchPhaseGoalChecks.credit(
		{"scoring": 0, "conceding": 1, "last_touch_team": 0, "scorer_team": 0,
		"helper_team": 0, "helper_age": MatchPhaseGoalChecks.ASSIST_WINDOW,
		"phase": "goal"}, {})
	assert_eq(found.size(), 1, "a stale helper passed")
	assert_eq(str(found[0].get("detail", "")), "the goal helper is outside the window",
		"the stale-helper breach kept the wrong message")


func test_goal_credit_rejects_a_score_that_moved_twice() -> void:
	var found := MatchPhaseGoalChecks.credit(
		{"scoring": 0, "conceding": 1, "last_touch_team": 0, "scorer_team": 0,
		"home": 2, "away": 0, "phase": "goal"}, {"home": 0, "away": 0})
	assert_eq(found.size(), 1, "a two-goal jump passed")
	assert_eq(str(found[0].get("detail", "")),
		"a goal did not move the score by one on the scoring side",
		"the score breach kept the wrong message")


func test_penalty_credit_is_empty_without_a_marked_penalty() -> void:
	assert_eq(MatchPhaseGoalChecks.penalty({}, {}).size(), 0,
		"empty facts took a penalty mark")
	assert_eq(MatchPhaseGoalChecks.penalty({"penalty": false}, {}).size(), 0,
		"an unmarked goal took a penalty mark")


func test_penalty_credit_rejects_an_own_goal() -> void:
	var found := MatchPhaseGoalChecks.penalty(
		{"penalty": true, "own_goal": true, "scoring": 0, "conceding": 1,
		"scorer_team": 0, "last_touch_id": 5, "taker_id": 5}, {})
	assert_eq(found.size(), 1, "an own goal kept a penalty mark")
	assert_eq(str(found[0].get("detail", "")), "a goal is both a penalty and an own goal",
		"the penalty own-goal breach kept the wrong message")


func test_penalty_credit_rejects_a_scorer_off_the_scoring_side() -> void:
	var found := MatchPhaseGoalChecks.penalty(
		{"penalty": true, "scoring": 0, "conceding": 1,
		"scorer_team": 1, "last_touch_id": 5, "taker_id": 5}, {})
	assert_eq(found.size(), 1, "an own-side penalty scorer passed")
	assert_eq(str(found[0].get("detail", "")), "a penalty goal names a player off the scoring side",
		"the penalty side breach kept the wrong message")


func test_penalty_credit_rejects_the_wrong_taker() -> void:
	var found := MatchPhaseGoalChecks.penalty(
		{"penalty": true, "scoring": 0, "conceding": 1,
		"scorer_team": 0, "last_touch_id": 5, "taker_id": 6}, {})
	assert_eq(found.size(), 1, "a penalty goal kept the wrong taker")
	assert_eq(str(found[0].get("detail", "")), "a penalty goal is not the taker's",
		"the taker breach kept the wrong message")


func test_penalty_credit_rejects_a_helper() -> void:
	var found := MatchPhaseGoalChecks.penalty(
		{"penalty": true, "scoring": 0, "conceding": 1,
		"scorer_team": 0, "last_touch_id": 5, "taker_id": 5, "helper_team": 0}, {})
	assert_eq(found.size(), 1, "a penalty goal kept a helper")
	assert_eq(str(found[0].get("detail", "")), "a penalty goal carries a helper",
		"the penalty helper breach kept the wrong message")


func _kickoff(score: Array, half: int, team: int, conceded: int) -> Dictionary:
	return {"phase": "restart", "scope": "kickoff", "half": half, "score": score.duplicate(),
		"kickoff_team": team, "goal_conceded_by": conceded,
		"restart": {"type": "kickoff", "team": team,
			"pos": Vector2(52.5, 34.0), "last_touch": -1}}


func _spot(kind: String, team: int) -> Vector2:
	match kind:
		"throw_in":
			return Vector2(30.0, 0.0)
		"corner":
			return Vector2(105.0, 0.0)
		"goal_kick":
			return Vector2(5.5, 34.0)
		"penalty":
			return Vector2(94.0, 34.0)
	return Vector2(52.5, 34.0)


func _sequence(seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var score := [0, 0]
	var half := 1
	var steps: Array = []
	steps.append(_kickoff(score, half, rng.randi_range(0, 1), -1))
	steps.append({"phase": "play", "half": half, "score": score.duplicate()})
	var actions := rng.randi_range(4, 14)
	for _i in range(actions):
		var roll := rng.randi_range(0, 9)
		if roll < 5:
			var kind: String = ["throw_in", "corner", "goal_kick", "free_kick", "penalty"][
				rng.randi_range(0, 4)]
			var last_touch := rng.randi_range(0, 1)
			var team := 1 - last_touch
			var spot := _spot(kind, team)
			var restart := {"type": kind, "team": team, "pos": spot,
				"last_touch": last_touch, "fresh": true,
				"base_delay": MatchRestartPace.wait_for(kind),
				"timer": MatchRestartPace.wait_for(kind)}
			restart["taker"] = {"id": 7, "team": team, "gk": kind == "goal_kick",
				"sent_off": false, "number": 5, "dist": 1.0}
			restart["outfield"] = [{"id": 7, "number": 5, "dist": 1.0},
				{"id": 8, "number": 9, "dist": 3.0}]
			if kind == "throw_in":
				restart["opponents"] = [rng.randf_range(2.0, 12.0), rng.randf_range(2.0, 20.0)]
			if kind == "corner" or kind == "free_kick":
				restart["gaps"] = [{"gap": rng.randf_range(9.2, 20.0), "x": 50.0,
					"y": 10.0, "own_x": 0.0}]
			if kind == "goal_kick":
				restart["box"] = [{"inside": false}]
			if kind in ["throw_in", "goal_kick", "corner", "free_kick"]:
				restart["team_gaps"] = [{"gap": rng.randf_range(3.4, 14.0)}]
			if kind == "corner":
				var sign_y := -1.0 if spot.y <= 34.0 else 1.0
				restart["kick"] = {"kind": "cross", "routine": "far_post",
					"aim": Vector2(99.5, 34.0 - sign_y * 5.5)}
			if kind == "free_kick":
				restart["kick"] = {"kind": "pass", "routine": "worked",
					"indirect": false, "distance": 40.0, "aim": spot}
			if kind == "kickoff":
				restart["hold"] = {"clock": 0.0, "margin": 0, "wasting": 0.0,
					"read": 0.5, "limit": 2700.0, "taker": true, "value": 0.0}
			steps.append({"phase": "restart", "half": half, "score": score.duplicate(),
				"restart": restart})
			steps.append({"phase": "play", "half": half, "score": score.duplicate()})
		elif roll < 8:
			var conceding := rng.randi_range(0, 1)
			score[1 - conceding] = int(score[1 - conceding]) + 1
			steps.append({"phase": "goal", "half": half, "score": score.duplicate(),
				"goal": true, "goal_conceded_by": conceding})
			steps.append(_kickoff(score, half, conceding, conceding))
			steps.append({"phase": "play", "half": half, "score": score.duplicate()})
		else:
			steps.append({"phase": "play", "half": half, "score": score.duplicate()})
	steps.append({"phase": "half_time", "half": half, "score": score.duplicate()})
	half += 1
	steps.append(_kickoff(score, half, 0, -1))
	steps.append({"phase": "play", "half": half, "score": score.duplicate()})
	steps.append({"phase": "full_time", "half": half, "score": score.duplicate(),
		"finished": true})
	return steps


func test_generated_sequences_keep_the_phase_facts() -> void:
	for seed in range(1, SEEDS + 1):
		var report := MatchPhaseConstraints.replay(_sequence(seed))
		assert_true(bool(report.get("ok", false)),
			"seed %d reported %s" % [seed, JSON.stringify(_ids(report))])


func _json_object(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		return parsed
	return {}


func _plant_cases() -> Array:
	var illegal := [_kickoff([0, 0], 1, 0, -1), {"phase": "goal", "half": 1,
		"score": [0, 1], "goal": true, "goal_conceded_by": 0}]
	var wrong_kickoff := [{"phase": "goal", "half": 1, "score": [0, 1], "goal": true,
		"goal_conceded_by": 0}, _kickoff([0, 1], 1, 1, 0)]
	var open_gate := [{"phase": "et_break", "half": 2, "score": [0, 0]},
		_kickoff([0, 0], 3, 0, -1)]
	open_gate[1]["requires_winner"] = false
	var wrong_restart := [{"phase": "restart", "half": 1, "score": [0, 0],
		"restart": {"type": "throw_in", "team": 0, "pos": Vector2(30.0, 0.0),
			"last_touch": 0}}]
	var score_drift := [{"phase": "play", "half": 1, "score": [2, 0], "goals_home": 0}]
	var returned := [{"phase": "play", "half": 1, "score": [0, 0], "sent_off": [1]},
		{"phase": "play", "half": 1, "score": [0, 0], "sent_off": []}]
	var goal_then_play := [{"phase": "goal", "half": 1, "score": [0, 1], "goal": true,
		"goal_conceded_by": 0}, {"phase": "play", "half": 1, "score": [0, 1]}]
	var wrong_half_gate := [{"phase": "play", "half": 2, "score": [0, 0]},
		{"phase": "half_time", "half": 2, "score": [0, 0]}]
	var possession_drift := [{"phase": "restart", "half": 1, "score": [0, 0],
		"restart": {"type": "kickoff", "team": 1, "pos": Vector2(52.5, 34.0),
			"last_touch": -1}, "possession_team": 0}]
	var short_plays_on := [{"phase": "play", "half": 1, "score": [0, 0],
		"on_pitch": [6, 11], "abandoned": false}]
	var wrong_award := [{"phase": "full_time", "half": 2, "score": [2, 1],
		"finished": true, "on_pitch": [6, 11], "abandoned": true,
		"abandon_reason": "forfeit", "abandon_live": [2, 1]}]
	var keeper_corner := [{"phase": "goal", "half": 1, "score": [1, 0], "goal": true,
		"goal_conceded_by": 1, "own_goal": false, "last_touch_team": 1,
		"last_touch_keeper": true, "scorer_team": 0}]
	var penalty_own := [{"phase": "goal", "half": 1, "score": [1, 0], "goal": true,
		"goal_conceded_by": 1, "own_goal": true, "penalty": true,
		"last_touch_team": 1, "scorer_team": 1, "taker_id": 7, "last_touch_id": 7}]
	var throw_in_crowd := [{"phase": "restart", "half": 1, "score": [0, 0],
		"restart": {"type": "throw_in", "team": 0, "pos": Vector2(30.0, 0.0),
			"last_touch": 1, "opponents": [1.2, 6.0]}}]
	var goal_kick_crowd := [{"phase": "restart", "half": 1, "score": [0, 0],
		"restart": {"type": "goal_kick", "team": 0, "pos": Vector2(5.5, 34.0),
			"last_touch": 1, "base_delay": 2.4, "timer": 2.4,
			"taker": {"id": 1, "team": 0, "gk": true, "sent_off": false, "number": 1,
				"dist": 0.5}, "box": [{"inside": true}]}}]
	var team_standoff_crowd := [{"phase": "restart", "half": 1, "score": [0, 0],
		"restart": {"type": "throw_in", "team": 0, "pos": Vector2(30.0, 0.0),
			"last_touch": 1, "base_delay": 1.5, "timer": 1.5,
			"taker": {"id": 2, "team": 0, "gk": false, "sent_off": false, "number": 2,
				"dist": 0.5}, "team_gaps": [{"gap": 1.2}]}}]
	var wrong_taker := [{"phase": "restart", "half": 1, "score": [0, 0],
		"restart": {"type": "corner", "team": 0, "pos": Vector2(105.0, 0.0),
			"last_touch": 1, "fresh": true,
			"taker": {"id": 9, "team": 0, "gk": false, "sent_off": false, "number": 3,
				"dist": 20.0},
			"outfield": [{"id": 8, "number": 2, "dist": 1.0},
				{"id": 9, "number": 3, "dist": 20.0}]}}]
	var ring_crowd := [{"phase": "restart", "half": 1, "score": [0, 0],
		"restart": {"type": "corner", "team": 0, "pos": Vector2(105.0, 0.0),
			"last_touch": 1,
			"gaps": [{"gap": 5.0, "x": 100.0, "y": 3.0, "own_x": 0.0}]}}]
	var near_post_wrong := [{"phase": "restart", "half": 1, "score": [0, 0],
		"restart": {"type": "corner", "team": 0, "pos": Vector2(105.0, 0.0),
			"last_touch": 1, "kick": {"kind": "cross", "routine": "near_post",
				"aim": Vector2(99.5, 39.5)}}}]
	var short_foul_wait := [{"phase": "restart", "half": 1, "score": [0, 0],
		"restart": {"type": "free_kick", "team": 0, "pos": Vector2(60.0, 34.0),
			"base_delay": 1.0, "timer": 1.0}}]
	var lead_hold_short := [{"phase": "restart", "half": 2, "score": [1, 0],
		"restart": {"type": "free_kick", "team": 0, "pos": Vector2(60.0, 34.0),
			"hold": {"clock": 4400.0, "margin": 1, "wasting": 0.9, "read": 0.5,
				"limit": 5400.0, "taker": true, "value": 0.5}}}]
	return [
		{"name": "illegal_phase_transition", "id": MatchPhaseConstraints.ID_TRANSITION,
			"steps": illegal},
		{"name": "goal_wrong_kickoff", "id": MatchPhaseConstraints.ID_GOAL,
			"steps": wrong_kickoff},
		{"name": "goal_before_its_kickoff", "id": MatchPhaseConstraints.ID_GOAL,
			"steps": goal_then_play},
		{"name": "open_period_gate", "id": MatchPhaseConstraints.ID_GATE,
			"steps": open_gate},
		{"name": "half_gate_closes_wrong_half", "id": MatchPhaseConstraints.ID_GATE,
			"steps": wrong_half_gate},
		{"name": "restart_wrong_cause", "id": MatchPhaseConstraints.ID_RESTART,
			"steps": wrong_restart},
		{"name": "possession_kept_after_restart", "id": MatchPhaseConstraints.ID_RESTART,
			"steps": possession_drift},
		{"name": "score_drift", "id": MatchPhaseConstraints.ID_SCORE,
			"steps": score_drift},
		{"name": "sendoff_returns", "id": MatchPhaseConstraints.ID_SENDOFF,
			"steps": returned},
		{"name": "short_side_plays_on", "id": MatchPhaseConstraints.ID_FLOOR,
			"steps": short_plays_on},
		{"name": "abandon_keeps_short_lead", "id": MatchPhaseConstraints.ID_AWARD,
			"steps": wrong_award},
		{"name": "keeper_last_touch_not_an_own_goal", "id": MatchPhaseConstraints.ID_GOAL_CREDIT,
			"steps": keeper_corner},
		{"name": "penalty_held_and_carried_in", "id": MatchPhaseConstraints.ID_PENALTY_GOAL,
			"steps": penalty_own},
		{"name": "throw_in_crowd", "id": MatchPhaseConstraints.ID_STANDOFF,
			"steps": throw_in_crowd},
		{"name": "goal_kick_box_crowd", "id": MatchPhaseConstraints.ID_BOX,
			"steps": goal_kick_crowd},
		{"name": "team_standoff_crowd", "id": MatchPhaseConstraints.ID_TEAM_STANDOFF,
			"steps": team_standoff_crowd},
		{"name": "nearest_outfielder_took_the_corner", "id": MatchPhaseConstraints.ID_TAKER,
			"steps": wrong_taker},
		{"name": "ring_opponent_inside_the_corner", "id": MatchPhaseConstraints.ID_RING,
			"steps": ring_crowd},
		{"name": "near_post_aimed_the_other_way", "id": MatchPhaseConstraints.ID_KICK,
			"steps": near_post_wrong},
		{"name": "foul_free_kick_waited_1s", "id": MatchPhaseConstraints.ID_WAIT,
			"steps": short_foul_wait},
		{"name": "leading_side_ignored_time_wasting", "id": MatchPhaseConstraints.ID_HOLD,
			"steps": lead_hold_short},
		{"name": "keeper_caught_outside_his_box", "id": MatchKeeperChecks.ID_AREA,
			"oracle": "keeper"},
		{"name": "keeper_caught_a_back_pass", "id": MatchKeeperChecks.ID_BAN,
			"oracle": "keeper"},
		{"name": "keeper_caught_a_throw_in", "id": MatchKeeperChecks.ID_BAN,
			"oracle": "keeper"},
		{"name": "keeper_re_handled_his_release", "id": MatchKeeperChecks.ID_REHANDLE,
			"oracle": "keeper"},
		{"name": "keeper_held_past_eight_seconds", "id": MatchKeeperChecks.ID_EIGHT,
			"oracle": "keeper"},
		{"name": "keeper_ai_elected_a_banned_claim", "id": MatchKeeperChecks.ID_AVOID,
			"oracle": "keeper"},
		{"name": "keeper_held_ball_stripped", "id": MatchKeeperChecks.ID_HOLD,
			"oracle": "keeper"},
		{"name": "keeper_short_kick_without_gates", "id": MatchKeeperChecks.ID_SHORT,
			"oracle": "keeper"},
		{"name": "keeper_feet_possession_stripped", "id": MatchKeeperChecks.ID_CONTEST,
			"oracle": "keeper"},
		{"name": "goal_net_ball_past_the_net", "id": MatchPhaseConstraints.ID_GOAL_NET,
			"oracle": "goal_net"},
		{"name": "out_touched_after_crossing", "id": MatchPhaseConstraints.ID_OUT,
			"oracle": "out"},
		{"name": "out_past_the_runoff", "id": MatchPhaseConstraints.ID_COAST,
			"oracle": "out"},
		{"name": "out_snapped_mid_coast", "id": MatchPhaseConstraints.ID_OUT_SNAP,
			"oracle": "out"},
		{"name": "out_goal_line_kind", "id": MatchPhaseConstraints.ID_OUT_KIND,
			"oracle": "out"},
		{"name": "out_spot_line", "id": MatchPhaseConstraints.ID_OUT_SPOT,
			"oracle": "out"},
		{"name": "out_placement_missing_end", "id": MatchPhaseConstraints.ID_PLACE,
			"oracle": "out"},
		{"name": "out_placement_clock_drift", "id": MatchPhaseConstraints.ID_PLACE,
			"oracle": "out"},
		{"name": "out_placement_rng_drawn", "id": MatchPhaseConstraints.ID_PLACE,
			"oracle": "out"},
		{"name": "out_goal_line_end_swapped", "id": MatchPhaseConstraints.ID_OUT_END,
			"oracle": "out"},
		{"name": "woodwork_frame_scored_as_mouth", "id": MatchPhaseConstraints.ID_WOODWORK,
			"oracle": "goal_line"},
		{"name": "woodwork_frame_swallowed_as_out", "id": MatchPhaseConstraints.ID_WOODWORK,
			"oracle": "goal_line"},
		{"name": "woodwork_rebound_outward", "id": MatchPhaseConstraints.ID_WOODWORK,
			"oracle": "woodwork"},
		{"name": "offside_misplaced", "id": MatchPhaseOffside.ID_POSITION,
			"oracle": "offside"},
		{"name": "offside_position_only", "id": MatchPhaseOffside.ID_INVOLVEMENT,
			"oracle": "offside"},
		{"name": "offside_reset_missed", "id": MatchPhaseOffside.ID_RESET,
			"oracle": "offside"},
		{"name": "offside_from_restart", "id": MatchPhaseOffside.ID_RESTART,
			"oracle": "offside"},
		{"name": "two_whistles", "id": MatchPhaseOffside.ID_ONE_WHISTLE,
			"oracle": "offside"},
		{"name": "offside_whistle_no_involvement", "id": MatchPhaseOffside.ID_INVOLVEMENT,
			"oracle": "offside"},
		{"name": "offside_block_reset", "id": MatchPhaseOffside.ID_RESET,
			"oracle": "offside"},
		{"name": "offside_direct_restart", "id": MatchPhaseOffside.ID_RESTART,
			"oracle": "offside"},
	]


func _offside_plant_ids(name: String) -> Array:
	MatchPhaseConstraints.enabled = true
	MatchPhaseOffside.clear()
	var eng := _probe()
	var passer = null
	var runner = null
	var defender = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			if passer == null:
				passer = p
			elif runner == null:
				runner = p
		elif p.team == 1 and not p.is_gk and defender == null:
			defender = p
	var found: Array = []
	match name:
		"offside_misplaced":
			passer.pos = Vector2(60.0, 34.0)
			eng.ball.pos = passer.pos
			for p in eng.players:
				if p.team == 1:
					p.pos = Vector2(72.0, 34.0)
			runner.pos = Vector2(40.0, 34.0)
			runner.offside_flag = true
			eng.offside_phase_team = 0
			found = MatchPhaseOffside.audit(eng, "mark", {"kicker": passer.id})
		"offside_position_only":
			found = MatchPhaseOffside.position_only_whistle(false)
		"offside_reset_missed":
			eng.offside_phase_team = 0
			found = MatchPhaseOffside.audit(eng, "claim",
				{"claimant": defender.id, "phase_team": 0})
		"offside_from_restart":
			runner.offside_flag = true
			eng.offside_phase_team = 0
			found = MatchPhaseOffside.audit(eng, "restart", {"kind": "free_kick"})
		"two_whistles":
			runner.offside_flag = true
			found = MatchPhaseOffside.audit(eng, "whistle", {"reason": "challenge",
				"player": passer.id})
		"offside_whistle_no_involvement":
			found = MatchPhaseOffside.position_only_whistle(false)
		"offside_block_reset":
			runner.offside_flag = true
			eng.offside_phase_team = 0
			var before: int = int(eng.offside_phases)
			eng.offside_phase_team = -1
			found = MatchPhaseOffside.audit(eng, "keep", {"phase_team": 0,
				"flags": [int(runner.id)]})
			eng.offside_phases = before
		"offside_direct_restart":
			var phases: int = int(eng.offside_phases)
			eng.offside_phases = phases + 1
			found = MatchPhaseOffside.audit(eng, "exempt", {"kind": "corner",
				"phases": phases})
			eng.offside_phases = phases
	MatchPhaseConstraints.enabled = false
	var out: Array = []
	for item in found:
		var id := str(Dictionary(item).get("id", ""))
		if not out.has(id):
			out.append(id)
	return out


func _out_plant_ids(name: String) -> Array:
	MatchPhaseConstraints.enabled = true
	MatchPhaseConstraints.clear()
	var eng := _probe()
	eng.ball.last_touch_team = 0
	var found: Array = []
	match name:
		"out_touched_after_crossing":
			eng.ball.pos = Vector2(30.0, -0.4)
			eng._lock_ball_out()
			MatchPhaseConstraints.clear()
			eng.ball.last_touch_id += 1
			found = MatchPhaseConstraints.audit("out", eng).get("breaches", [])
		"out_past_the_runoff":
			eng.ball.pos = Vector2(30.0, -0.4)
			eng._lock_ball_out()
			MatchPhaseConstraints.clear()
			eng.ball.pos.y = -3.2
			found = MatchPhaseConstraints.audit("out", eng).get("breaches", [])
		"out_snapped_mid_coast":
			var facts := _throw_in_facts(0.5, 5.0)
			eng._start_restart("throw_in", 1, Vector2(30.0, 0.0), false, facts)
			found = MatchPhaseConstraints.breaches()
		"out_goal_line_kind":
			var wrong := _throw_in_facts(3.0, 0.0)
			wrong["line"] = "goal_line"
			wrong["axis"] = "x"
			wrong["side"] = 105.0
			wrong["cross"] = Vector2(105.0, 10.0)
			wrong["kind"] = "goal_kick"
			wrong["defender"] = 1
			eng.ball.last_touch_team = 0
			eng._start_restart("corner", 0, Vector2(105.0, 0.0), false, wrong)
			found = MatchPhaseConstraints.breaches()
		"out_spot_line":
			var moved := _throw_in_facts(3.0, 0.0)
			moved["line"] = "goal_line"
			moved["axis"] = "x"
			moved["side"] = 105.0
			moved["cross"] = Vector2(105.0, 30.0)
			moved["kind"] = "corner"
			moved["team"] = 0
			moved["defender"] = 1
			moved["last_touch"] = 1
			eng.ball.last_touch_team = 1
			eng._start_restart("corner", 0, Vector2(105.0, 60.0), false, moved)
			found = MatchPhaseConstraints.breaches()
		"out_goal_line_end_swapped":
			eng.half = 2
			eng.teams[0]["dir"] = -1
			eng.teams[1]["dir"] = 1
			eng.ball.pos = Vector2(-0.2, 34.0)
			eng.ball.last_touch_team = 1
			eng._lock_out({"line": "goal_line", "axis": "x", "side": 105.0,
				"cross": Vector2(105.0, 34.0)}, 1)
			MatchPhaseConstraints.clear()
			found = MatchPhaseConstraints.audit("out", eng).get("breaches", [])
		"out_placement_missing_end":
			eng._start_restart("throw_in", 1, Vector2(30.0, 0.0), false,
				_throw_in_facts(3.0, 0.0))
			MatchPhaseConstraints.clear()
			eng.restart["place_elapsed"] = 0.1
			found = MatchPhaseConstraints.audit("restart", eng).get("breaches", [])
		"out_placement_clock_drift":
			eng.clock = 500.0
			eng._start_restart("throw_in", 1, Vector2(30.0, 0.0), false,
				_placement_facts("throw_in"))
			MatchPhaseConstraints.clear()
			eng.clock += 0.4
			eng.restart["place_elapsed"] = 0.1
			found = MatchPhaseConstraints.audit("restart", eng).get("breaches", [])
		"out_placement_rng_drawn":
			eng._start_restart("throw_in", 1, Vector2(30.0, 0.0), false,
				_placement_facts("throw_in"))
			MatchPhaseConstraints.clear()
			eng.restart["place_elapsed"] = 0.1
			eng.restart["place_rng_ok"] = false
			found = MatchPhaseConstraints.audit("restart", eng).get("breaches", [])
	MatchPhaseConstraints.enabled = false
	return _out_ids(found)


func test_the_placement_plants_are_caught() -> void:
	for raw_name in ["out_placement_missing_end", "out_placement_clock_drift",
			"out_placement_rng_drawn"]:
		var name := str(raw_name)
		var tripped := _out_plant_ids(name)
		assert_true(tripped.has(MatchPhaseOutConstraints.ID_PLACE),
			"plant %s slipped: %s" % [name, JSON.stringify(tripped)])


func _goal_net_plant_ids(name: String) -> Array:
	MatchPhaseConstraints.enabled = true
	MatchPhaseConstraints.clear()
	var eng := _probe()
	eng.phase = "goal"
	eng.last_goal = {"team": 0, "conceded_by": 1}
	var found: Array = []
	match name:
		"goal_net_ball_past_the_net":
			eng.ball.pos = Vector2(eng.L + 2.0, eng.W * 0.5)
			eng.ball.vel = Vector2.ZERO
			eng.ball.z = 0.0
			found = MatchPhaseConstraints.audit("goal_net", eng).get("breaches", [])
	MatchPhaseConstraints.enabled = false
	return _out_ids(found)


func _goal_line_plant_ids(name: String) -> Array:
	MatchPhaseConstraints.enabled = true
	MatchPhaseConstraints.clear()
	var eng := _probe()
	var found: Array = []
	match name:
		"woodwork_frame_scored_as_mouth":
			eng.goal_line_audit = {"cross": Vector2(eng.W * 0.5, 1.0),
				"verdict": "goal_mouth", "shot_branch": "frame", "planned_goal": false}
			found = MatchPhaseConstraints.audit("goal_line", eng).get("breaches", [])
		"woodwork_frame_swallowed_as_out":
			eng.goal_line_audit = {
				"cross": Vector2(eng.W * 0.5 + eng.GOAL_W * 0.5 + 0.07, 1.0),
				"verdict": "out", "shot_branch": "frame", "planned_goal": false}
			found = MatchPhaseConstraints.audit("goal_line", eng).get("breaches", [])
	MatchPhaseConstraints.enabled = false
	return _out_ids(found)


func _woodwork_plant_ids(name: String) -> Array:
	MatchPhaseConstraints.enabled = true
	MatchPhaseConstraints.clear()
	var eng := _probe()
	eng.woodwork_audit = {
		"goal_team": 1, "frame": "post", "goal_line": eng.L,
		"shot_branch": "frame", "planned_goal": false, "last_touch_team": 0,
		"credited": true, "incoming_vel": Vector2(-22.0, 0.0),
		"woodwork_before": 0, "woodwork_after": 1,
		"rebound_pos": Vector2(eng.L + 0.55, 34.0),
		"rebound_vel": Vector2(22.0 * 0.55, 0.0),
		"shot_cleared": true, "ball_branch": "", "ball_planned_goal": false,
		"out_of_play": false,
	}
	var found: Array = []
	if name == "woodwork_rebound_outward":
		found = MatchPhaseConstraints.audit("woodwork", eng).get("breaches", [])
	MatchPhaseConstraints.enabled = false
	return _out_ids(found)


func test_the_goal_line_plants_are_caught() -> void:
	for item in _plant_cases():
		var plant: Dictionary = item
		var name := str(plant.get("name", ""))
		var tripped: Array = []
		match str(plant.get("oracle", "")):
			"goal_line":
				tripped = _goal_line_plant_ids(name)
			"woodwork":
				tripped = _woodwork_plant_ids(name)
			"out":
				if str(plant.get("id", "")) == MatchPhaseConstraints.ID_OUT_END:
					tripped = _out_plant_ids(name)
				else:
					continue
			_:
				continue
		assert_true(tripped.has(plant["id"]),
			"plant %s slipped: %s" % [name, JSON.stringify(tripped)])


func test_the_goal_net_plant_is_caught() -> void:
	var tripped := _goal_net_plant_ids("goal_net_ball_past_the_net")
	assert_true(tripped.has(MatchPhaseConstraints.ID_GOAL_NET),
		"the goal net plant slipped: %s" % JSON.stringify(tripped))


func _keeper_plant_ids(name: String) -> Array:
	MatchKeeperChecks.enabled = true
	MatchKeeperChecks.clear()
	var found: Array = []
	match name:
		"keeper_caught_outside_his_box":
			found = MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": false,
				"saved": true, "restart": "", "indirect": false,
				"last_team": 1, "keeper_team": 0, "last_kind": "kick", "last_id": 7,
				"keeper_id": 0}).get("breaches", [])
		"keeper_caught_a_back_pass":
			found = MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": true,
				"saved": true, "restart": "", "indirect": false,
				"last_team": 0, "keeper_team": 0, "last_kind": "kick", "last_id": 3,
				"keeper_id": 0}).get("breaches", [])
		"keeper_caught_a_throw_in":
			found = MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": true,
				"saved": true, "restart": "", "indirect": false,
				"last_team": 0, "keeper_team": 0, "last_kind": "throw_in", "last_id": 3,
				"keeper_id": 0}).get("breaches", [])
		"keeper_re_handled_his_release":
			found = MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": true,
				"saved": true, "restart": "", "indirect": false,
				"last_team": 0, "keeper_team": 0, "last_kind": "parry", "last_id": 0,
				"keeper_id": 0}).get("breaches", [])
		"keeper_held_past_eight_seconds":
			found = MatchKeeperChecks.audit("eight", {"hands_used": true,
				"hand_seconds": 9.0, "restart": "throw_in", "corner_side_ok": false}).get("breaches", [])
		"keeper_ai_elected_a_banned_claim":
			found = MatchKeeperChecks.audit("decide", {"attempted_illegal": true}).get("breaches", [])
		"keeper_held_ball_stripped":
			found = MatchKeeperChecks.audit("hold", {"holding": true, "stripped": true}).get("breaches", [])
		"keeper_short_kick_without_gates":
			found = MatchKeeperChecks.audit("release", {"short": true, "possession": 0.5,
				"pressure": 0.9, "roll": false, "mate_near": true}).get("breaches", [])
		"keeper_feet_possession_stripped":
			found = MatchKeeperChecks.audit("contest", {"protected": true, "stripped": true,
				"touch_transferred": true}).get("breaches", [])
	MatchKeeperChecks.enabled = false
	var out: Array = []
	for item in found:
		var id := str(Dictionary(item).get("id", ""))
		if not out.has(id):
			out.append(id)
	return out
	var clean := _sequence(7)
	assert_true(bool(MatchPhaseConstraints.replay(clean).get("ok", false)), "a clean sequence failed")
	for item in _plant_cases():
		var plant_case: Dictionary = item
		var tripped: Array
		if str(plant_case.get("oracle", "")) == "offside":
			tripped = _offside_plant_ids(str(plant_case["name"]))
		elif str(plant_case.get("oracle", "")) == "out":
			tripped = _out_plant_ids(str(plant_case["name"]))
		elif str(plant_case.get("oracle", "")) == "keeper":
			tripped = _keeper_plant_ids(str(plant_case["name"]))
		elif str(plant_case.get("oracle", "")) == "goal_net":
			tripped = _goal_net_plant_ids(str(plant_case["name"]))
		else:
			tripped = _ids(MatchPhaseConstraints.replay(plant_case["steps"]))
		assert_true(tripped.has(plant_case["id"]),
			"plant %s slipped: %s" % [plant_case["name"], JSON.stringify(tripped)])


func test_every_tiered_corpus_plant_is_driven_here() -> void:
	var driven: Array = []
	for item in _plant_cases():
		driven.append(str(Dictionary(item).get("name", "")))
	var tiers: Dictionary = {}
	for row in _json_object(REGISTRY).get("predicates", []):
		var predicate: Dictionary = row
		tiers[str(predicate.get("id", ""))] = predicate.get("tiers", [])
	var missing: Array = []
	for entry in _json_object(PLANTS).get("plants", []):
		var plant: Dictionary = entry
		if bool(plant.get("miss", false)):
			continue
		for raw_id in plant.get("expected", []):
			var owned: Array = tiers.get(str(raw_id), [])
			var name := str(plant.get("name", ""))
			if (owned.has("A") or owned.has("B")) and not driven.has(name) and not missing.has(name):
				missing.append(name)
	assert_true(missing.is_empty(),
		"tier A/B plants this fuzz never drives: %s" % JSON.stringify(missing))


func test_seeded_out_coasts_finish_with_a_clean_restart() -> void:
	for seed in range(1, COAST_SEEDS + 1):
		var eng := _probe()
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		if seed % 2 == 0:
			eng.ball.pos = Vector2(rng.randf_range(1.0, 104.0),
				-0.2 if seed % 4 == 0 else 68.2)
		else:
			eng.ball.pos = Vector2(105.0 if seed % 3 == 0 else 0.0,
				rng.randf_range(1.0, 67.0))
		eng.ball.vel = Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0))
		eng.ball.last_touch_team = rng.randi_range(-1, 1)
		eng._lock_ball_out()
		if not eng.out_of_play:
			continue
		var ticks := 0
		while eng.out_of_play and ticks < 600:
			eng._ball_physics(1.0 / 60.0)
			eng._update_out(1.0 / 60.0)
			ticks += 1
		assert_false(eng.restart.is_empty(), "seed %d never reached a restart" % seed)
		var out: Dictionary = eng.restart.get("out", {})
		var found := MatchPhaseOutConstraints.restart_checks(str(eng.restart["type"]),
			int(eng.restart["team"]), eng.restart["pos"], out)
		assert_true(found.is_empty(),
			"seed %d reported %s" % [seed, JSON.stringify(found)])


func _throw_in_facts(distance: float, speed: float) -> Dictionary:
	return {"line": "touchline", "axis": "y", "side": 0.0, "cross": Vector2(30.0, 0.0),
		"kind": "throw_in", "team": 1, "defender": -1, "last_touch": 0,
		"possession": 0, "loose": false, "distance": distance, "speed": speed}


func _out_ids(found: Array) -> Array:
	var ids: Array = []
	for item in found:
		var id := str(Dictionary(item).get("id", ""))
		if not ids.has(id):
			ids.append(id)
	return ids


func test_seeded_coast_bands_trip_only_past_the_runoff_or_a_near_stop() -> void:
	var rng := RandomNumberGenerator.new()
	for seed in range(1, SEEDS + 1):
		rng.seed = seed
		var distance := rng.randf_range(0.0, 3.5)
		var speed := rng.randf_range(0.0, 0.2)
		var facts := _throw_in_facts(distance, speed)
		var found := MatchPhaseOutConstraints.restart_checks("throw_in", 1, Vector2(30.0, 0.0), facts)
		var ids := _out_ids(found)
		var should_snap := distance < MatchPhaseOutConstraints.OUT_RUNOFF_M - 0.01 \
			and speed > MatchPhaseOutConstraints.OUT_STOP_SPEED + 0.01
		assert_eq(ids.has(MatchPhaseOutConstraints.ID_OUT_SNAP), should_snap,
			"seed %d read %.2f m / %.2f m/s as %s" % [seed, distance, speed, ids])


func test_a_corrupt_out_restart_is_caught() -> void:
	var facts := _throw_in_facts(3.0, 0.0)
	var wrong_kind := MatchPhaseOutConstraints.restart_checks("corner", 1,
		Vector2(30.0, 0.0), facts)
	assert_true(_out_ids(wrong_kind).has(MatchPhaseOutConstraints.ID_OUT_KIND),
		"a throw-in wearing a corner's name slipped")
	var wrong_team := MatchPhaseOutConstraints.restart_checks("throw_in", 0,
		Vector2(30.0, 0.0), facts)
	assert_true(_out_ids(wrong_team).has(MatchPhaseOutConstraints.ID_OUT_KIND),
		"a throw-in to the touching side slipped")
	var wrong_spot := MatchPhaseOutConstraints.restart_checks("throw_in", 1,
		Vector2(31.0, 0.0), facts)
	assert_true(_out_ids(wrong_spot).has(MatchPhaseOutConstraints.ID_OUT_SPOT),
		"a throw-in off the crossing length slipped")
	var early := MatchPhaseOutConstraints.restart_checks("throw_in", 1,
		Vector2(30.0, 0.0), _throw_in_facts(0.8, 4.0))
	assert_true(_out_ids(early).has(MatchPhaseOutConstraints.ID_OUT_SNAP),
		"a snap inside the run-off slipped")


func test_the_out_oracle_reads_every_exit_shape() -> void:
	var corner := _throw_in_facts(3.0, 0.0)
	corner["line"] = "goal_line"
	corner["axis"] = "x"
	corner["side"] = 105.0
	corner["cross"] = Vector2(105.0, 10.0)
	corner["kind"] = "corner"
	corner["team"] = 0
	corner["defender"] = 1
	corner["last_touch"] = 1
	assert_true(_out_ids(MatchPhaseOutConstraints.restart_checks("corner", 0,
		Vector2(105.0, 60.0), corner)).has(MatchPhaseOutConstraints.ID_OUT_SPOT),
		"a corner on the wrong flag slipped")
	assert_true(_out_ids(MatchPhaseOutConstraints.restart_checks("corner", 0,
		Vector2(104.0, 0.0), corner)).has(MatchPhaseOutConstraints.ID_OUT_SPOT),
		"a corner off the crossed line slipped")
	var goal_kick := _throw_in_facts(3.0, 0.0)
	goal_kick["line"] = "goal_line"
	goal_kick["axis"] = "x"
	goal_kick["side"] = 0.0
	goal_kick["cross"] = Vector2(0.0, 20.0)
	goal_kick["kind"] = "goal_kick"
	goal_kick["team"] = 0
	goal_kick["defender"] = 0
	goal_kick["last_touch"] = 1
	assert_true(_out_ids(MatchPhaseOutConstraints.restart_checks("goal_kick", 0,
		Vector2(10.0, 10.0), goal_kick)).has(MatchPhaseOutConstraints.ID_OUT_SPOT),
		"a goal kick off the six-yard line slipped")
	var wide := goal_kick.duplicate(true)
	wide["defender"] = -1
	wide["last_touch"] = -1
	assert_true(_out_ids(MatchPhaseOutConstraints.restart_checks("goal_kick", 0,
		Vector2(5.5, 34.0), wide)).has(MatchPhaseOutConstraints.ID_OUT_KIND),
		"a goal-line exit with no defending side slipped")
	var unknown := _throw_in_facts(3.0, 0.0)
	unknown["line"] = "sideline"
	assert_true(_out_ids(MatchPhaseOutConstraints.restart_checks("throw_in", 1,
		Vector2(30.0, 0.0), unknown)).has(MatchPhaseOutConstraints.ID_OUT_KIND),
		"an unknown exit line slipped")
	var aside := _throw_in_facts(3.0, 0.0)
	aside["last_touch"] = -1
	aside["loose"] = true
	assert_true(_out_ids(MatchPhaseOutConstraints.restart_checks("throw_in", 0,
		Vector2(30.0, 0.0), aside)).has(MatchPhaseOutConstraints.ID_OUT_KIND),
		"an untouched throw-in to the home side slipped")
	aside["loose"] = false
	aside["possession"] = 1
	assert_false(_out_ids(MatchPhaseOutConstraints.restart_checks("throw_in", 0,
		Vector2(30.0, 0.0), aside)).has(MatchPhaseOutConstraints.ID_OUT_KIND),
		"an untouched throw-in to the side without the ball was faulted")
	assert_true(_out_ids(MatchPhaseOutConstraints.restart_checks("throw_in", 1,
		Vector2(30.0, 0.0), aside)).has(MatchPhaseOutConstraints.ID_OUT_KIND),
		"an untouched throw-in to the side in possession slipped")
	corner["cross"] = Vector2(105.0, 0.0)
	assert_false(_out_ids(MatchPhaseOutConstraints.restart_checks("corner", 0,
		Vector2(105.0, 0.0), corner)).has(MatchPhaseOutConstraints.ID_OUT_SPOT),
		"a corner on its own flag was faulted")


func test_a_clean_sequence_over_extra_time_and_shootout_stays_green() -> void:
	var steps: Array = [
		_kickoff([0, 0], 1, 0, -1),
		{"phase": "play", "half": 1, "score": [0, 0]},
		{"phase": "half_time", "half": 1, "score": [0, 0]},
		_kickoff([0, 0], 2, 0, -1),
		{"phase": "play", "half": 2, "score": [0, 0]},
		{"phase": "et_break", "half": 2, "score": [0, 0]},
		{"phase": "restart", "scope": "kickoff", "half": 3, "score": [0, 0],
			"requires_winner": true, "extra_time_allowed": true, "kickoff_team": 0,
			"restart": {"type": "kickoff", "team": 0, "pos": Vector2(52.5, 34.0),
				"last_touch": -1}},
		{"phase": "play", "half": 3, "score": [0, 0], "requires_winner": true},
		{"phase": "et_break", "half": 3, "score": [0, 0], "requires_winner": true},
		{"phase": "restart", "scope": "kickoff", "half": 4, "score": [0, 0],
			"requires_winner": true, "extra_time_allowed": true, "kickoff_team": 0,
			"restart": {"type": "kickoff", "team": 0, "pos": Vector2(52.5, 34.0),
				"last_touch": -1}},
		{"phase": "play", "half": 4, "score": [0, 0], "requires_winner": true},
		{"phase": "shootout", "half": 4, "score": [0, 0], "requires_winner": true},
		{"phase": "full_time", "half": 4, "score": [0, 0], "requires_winner": true,
			"finished": true},
	]
	var report := MatchPhaseConstraints.replay(steps)
	assert_true(bool(report.get("ok", false)),
		"a clean extra-time sequence reported %s" % JSON.stringify(_ids(report)))


func test_seeded_offside_positions_match_the_order_of_the_three_inputs() -> void:
	var eng := _probe()
	var rng := RandomNumberGenerator.new()
	for seed in range(1, SEEDS + 1):
		rng.seed = seed
		var ball := rng.randf_range(-5.0, 110.0)
		var second := rng.randf_range(-5.0, 110.0)
		var runner := rng.randf_range(-5.0, 110.0)
		var expected: bool = runner > ball + 0.35 and runner > 52.5 and runner > second + 0.45
		var got := MatchPhaseOffside.position_of(eng, 0, Vector2(runner, 34.0),
			Vector2(ball, 34.0), second)
		assert_eq(got, expected, "seed %d read position %s, not %s" % [seed, str(got), str(expected)])


func test_a_whistle_only_follows_defined_involvement() -> void:
	for seed in range(1, SEEDS + 1):
		var involved := seed % 2 == 0
		var found := MatchPhaseOffside.position_only_whistle(involved)
		assert_eq(found.is_empty(), involved,
			"seed %d judged involvement %s wrongly" % [seed, str(involved)])


func _probe() -> MatchEngine:
	var eng := MatchEngine.new(1)
	eng.phase = "play"
	eng.ball.owner_id = -1
	return eng


const TRIES := 60


func _eng(seed_in: int = 21) -> MatchEngine:
	var eng := MatchEngine.new(seed_in)
	eng.phase = "play"
	eng.restart = {}
	eng.ball.owner_id = -1
	return eng


func _gk(eng, t: int):
	return eng._gk_of(t)


func _keeper_outfield(eng, t: int):
	for p in eng.players:
		if p.team == t and not p.is_gk:
			return p
	return null


func _put(p, pos: Vector2) -> void:
	p.pos = pos
	p.target = pos
	p.vel = Vector2.ZERO
	p.cooldown = 0.0


func _keeper_events(eng, kind: String) -> int:
	var n := 0
	for e in eng.events:
		if str(e.get("type", "")) == kind:
			n += 1
	return n


func test_a_legal_shot_inside_the_box_is_still_held() -> void:
	var held := 0
	for seed_in in range(TRIES):
		var eng := _eng(seed_in)
		var gk = _gk(eng, 0)
		_put(gk, eng.own_goal_pos(0) + Vector2(2.0, 0.0))
		eng.ball.pos = gk.pos + Vector2(0.6, 0.0)
		eng.ball.vel = Vector2(14.0, 0.0)
		eng.ball.last_play_team = 1
		eng.ball.last_play_kind = "kick"
		eng.ball.last_play_id = 900
		eng.ball.shot_team = 1
		eng.ball.shot_time = eng.clock
		eng.ball.shot_saved = false
		eng._gk_claim(gk, 0.4)
		if eng.ball.owner_id == gk.id:
			held += 1
			assert_gte(gk.hand_since, 0.0, "a legal catch did not start the hand clock")
	assert_gt(held, 0, "the keeper never held a legal shot from inside his box")


func test_a_back_pass_is_an_indirect_free_kick_not_a_save() -> void:
	var eng := _eng(31)
	var gk = _gk(eng, 0)
	_put(gk, eng.own_goal_pos(0) + Vector2(6.0, 0.0))
	var mate = _keeper_outfield(eng, 0)
	eng.ball.pos = gk.pos + Vector2(0.6, 0.0)
	eng.ball.vel = Vector2(6.0, 0.0)
	eng.ball.last_play_team = 0
	eng.ball.last_play_kind = "kick"
	eng.ball.last_play_id = mate.id
	eng._gk_claim(gk, 0.4)
	assert_eq(str(eng.restart.get("type", "")), "free_kick",
		"a teammate's back pass did not earn a free kick")
	assert_true(bool(eng.restart.get("indirect", false)),
		"a back-pass free kick was not indirect")
	assert_eq(int(eng.restart.get("team", -1)), 1, "the back-pass free kick went to the wrong side")
	assert_ne(eng.ball.owner_id, gk.id, "the keeper still held a back pass")
	assert_eq(int(gk.stats["saves"]), 0, "a back pass was counted as a save")


func test_a_teammate_throw_in_is_an_indirect_free_kick() -> void:
	var eng := _eng(32)
	var gk = _gk(eng, 0)
	_put(gk, eng.own_goal_pos(0) + Vector2(6.0, 0.0))
	var mate = _keeper_outfield(eng, 0)
	eng.ball.pos = gk.pos + Vector2(0.6, 0.0)
	eng.ball.vel = Vector2(5.0, 0.0)
	eng.ball.last_play_team = 0
	eng.ball.last_play_kind = "throw_in"
	eng.ball.last_play_id = mate.id
	eng._gk_claim(gk, 0.4)
	assert_eq(str(eng.restart.get("type", "")), "free_kick",
		"a teammate's throw-in did not earn a free kick")
	assert_true(bool(eng.restart.get("indirect", false)),
		"a throw-in free kick was not indirect")
	assert_eq(int(gk.stats["saves"]), 0, "a throw-in was counted as a save")


func test_handling_outside_the_box_is_a_direct_free_kick() -> void:
	var eng := _eng(33)
	var gk = _gk(eng, 0)
	var own := eng.own_goal_pos(0)
	_put(gk, own + Vector2(20.0, 0.0))
	assert_false(eng.in_penalty_box(gk.pos, 0), "fixture placed the keeper inside his box")
	eng.ball.pos = gk.pos + Vector2(0.6, 0.0)
	eng.ball.vel = Vector2(6.0, 0.0)
	eng.ball.last_play_team = 1
	eng.ball.last_play_kind = "kick"
	eng.ball.last_play_id = 900
	eng._gk_claim(gk, 0.4)
	assert_eq(str(eng.restart.get("type", "")), "free_kick",
		"a keeper handling outside his box did not earn a free kick")
	assert_false(bool(eng.restart.get("indirect", false)),
		"a keeper's outside-the-box handle was made indirect")
	assert_eq(int(gk.stats["saves"]), 0, "an outside-the-box handle was counted as a save")


func test_a_re_handle_after_release_is_an_indirect_free_kick() -> void:
	var eng := _eng(34)
	var gk = _gk(eng, 0)
	_put(gk, eng.own_goal_pos(0) + Vector2(6.0, 0.0))
	eng.ball.pos = gk.pos + Vector2(0.6, 0.0)
	eng.ball.vel = Vector2(6.0, 0.0)
	eng.ball.last_play_team = 0
	eng.ball.last_play_kind = "parry"
	eng.ball.last_play_id = gk.id
	eng._gk_claim(gk, 0.4)
	assert_eq(str(eng.restart.get("type", "")), "free_kick",
		"a keeper re-handling his own release earned no free kick")
	assert_true(bool(eng.restart.get("indirect", false)),
		"a re-handle free kick was not indirect")


func test_holding_past_eight_seconds_is_a_corner_at_the_nearer_flag() -> void:
	var eng := _eng(35)
	eng.clock = 20.0
	var gk = _gk(eng, 0)
	var own := eng.own_goal_pos(0)
	_put(gk, Vector2(own.x + 6.0, 8.0))
	eng.ball.pos = gk.pos
	eng.ball.owner_id = gk.id
	eng.ball.vel = Vector2.ZERO
	gk.has_ball = true
	gk.hand_since = eng.clock - 8.5
	eng._check_keeper_eight()
	assert_eq(str(eng.restart.get("type", "")), "corner",
		"an eight-second hold did not earn a corner")
	assert_eq(int(eng.restart.get("team", -1)), 1, "the eight-second corner went to the wrong side")
	assert_almost_eq((eng.restart["pos"] as Vector2).y, 0.0, 0.01,
		"the corner did not go to the flag nearer the keeper")


func test_a_short_hold_is_released_before_eight_seconds() -> void:
	var eng := _eng(36)
	eng.clock = 20.0
	var gk = _gk(eng, 0)
	eng.ball.owner_id = gk.id
	gk.hand_since = eng.clock - 0.8
	eng._check_keeper_eight()
	assert_ne(str(eng.restart.get("type", "")), "corner",
		"a short hold was stopped for a corner")
	assert_gte(gk.hand_since, 0.0, "the hand clock was cleared inside the limit")


func test_a_held_ball_is_never_stripped() -> void:
	var eng := _eng(37)
	eng.clock = 20.0
	var gk = _gk(eng, 0)
	_put(gk, eng.own_goal_pos(0) + Vector2(4.0, 0.0))
	var opp = _keeper_outfield(eng, 1)
	_put(opp, gk.pos + Vector2(1.2, 0.0))
	eng.ball.owner_id = gk.id
	eng.ball.pos = gk.pos
	eng.ball.vel = Vector2.ZERO
	gk.has_ball = true
	gk.hand_since = eng.clock - 0.3
	eng._settle_possession(1.0 / 60.0)
	assert_eq(eng.ball.owner_id, gk.id, "an opponent stripped a keeper holding a legal catch")
	assert_gte(gk.hand_since, 0.0, "the held catch lost its hand clock")


func test_the_runtime_hold_audit_never_reports_a_strip() -> void:
	MatchKeeperChecks.enabled = true
	MatchKeeperChecks.clear()
	var eng := _eng(39)
	var gk = _gk(eng, 0)
	_put(gk, eng.own_goal_pos(0) + Vector2(4.0, 0.0))
	var opp = _keeper_outfield(eng, 1)
	_put(opp, gk.pos + Vector2(1.1, 0.0))
	eng.ball.owner_id = gk.id
	eng.ball.pos = gk.pos
	eng.ball.vel = Vector2.ZERO
	gk.has_ball = true
	gk.hand_since = eng.clock - 0.3
	eng._settle_possession(1.0 / 60.0)
	assert_eq(MatchKeeperChecks.breaches().size(), 0,
		"the runtime hold audit faulted a clean hold: %s" % JSON.stringify(MatchKeeperChecks.breaches()))
	MatchKeeperChecks.enabled = false


func test_keeper_feet_possession_inside_the_box_is_protected() -> void:
	var eng := _eng(40)
	eng.clock = 20.0
	var gk = _gk(eng, 0)
	_put(gk, eng.own_goal_pos(0) + Vector2(4.0, 0.0))
	var opp = _keeper_outfield(eng, 1)
	_put(opp, gk.pos + Vector2(1.2, 0.0))
	eng.ball.owner_id = gk.id
	eng.ball.pos = gk.pos
	eng.ball.vel = Vector2.ZERO
	gk.has_ball = true
	gk.hand_since = -1.0
	eng.keeper_feet_guard_id = -1
	eng._settle_possession(1.0 / 60.0)
	assert_eq(eng.ball.owner_id, gk.id, "an opponent stripped a protected keeper at his feet")
	assert_eq(eng.keeper_feet_guard_id, gk.id, "the feet possession did not open a guard window")
	assert_almost_eq(eng.keeper_feet_guard_until, eng.clock + MatchEngine.KEEPER_FEET_GUARD, 0.001,
		"the guard window is not two seconds")


func test_the_feet_window_ends_and_normal_tackles_return() -> void:
	var eng := _eng(41)
	eng.clock = 20.0
	var gk = _gk(eng, 0)
	_put(gk, eng.own_goal_pos(0) + Vector2(4.0, 0.0))
	var opp = _keeper_outfield(eng, 1)
	_put(opp, gk.pos + Vector2(1.1, 0.0))
	eng.ball.owner_id = gk.id
	eng.ball.pos = gk.pos
	eng.ball.vel = Vector2.ZERO
	gk.has_ball = true
	gk.hand_since = -1.0
	eng._settle_possession(1.0 / 60.0)
	eng.clock = eng.keeper_feet_guard_until + 0.01
	var dispossessed := false
	for _i in range(24):
		opp.cooldown = 0.0
		eng._settle_possession(1.0 / 60.0)
		if eng.ball.owner_id != gk.id:
			dispossessed = true
			break
	assert_true(dispossessed, "the normal tackle never returned after the feet window")


func test_releasing_the_ball_ends_the_feet_window() -> void:
	var eng := _eng(42)
	eng.clock = 20.0
	var gk = _gk(eng, 0)
	_put(gk, eng.own_goal_pos(0) + Vector2(4.0, 0.0))
	eng.ball.owner_id = gk.id
	eng.ball.pos = gk.pos
	eng.ball.vel = Vector2.ZERO
	gk.hand_since = -1.0
	eng._settle_possession(1.0 / 60.0)
	assert_eq(eng.keeper_feet_guard_id, gk.id, "the feet possession did not arm the window")
	eng.ball.owner_id = -1
	eng._settle_possession(1.0 / 60.0)
	assert_eq(eng.keeper_feet_guard_id, -1, "the release did not close the feet window")


func test_the_contest_audit_faults_a_stripped_feet_window() -> void:
	var found: Array = MatchKeeperChecks.audit("contest", {"protected": true,
		"stripped": true, "touch_transferred": true}).get("breaches", [])
	assert_eq(found.size(), 2, "a stripped protected window did not fault both parts")
	assert_eq(str((found[0] as Dictionary).get("id", "")), MatchKeeperChecks.ID_CONTEST,
		"the contest breach lost its id")


func test_a_goal_from_an_illegal_contest_touch_is_not_an_own_goal() -> void:
	var eng := _engine(43)
	var attacker = _outfield(eng, 0)
	var gk = _gk(eng, 1)
	eng.ball.last_touch_id = gk.id
	eng.ball.last_touch_team = 1
	eng.ball.last_touch_fair = false
	eng.ball.fair_touch_id = attacker.id
	eng.ball.fair_touch_team = 0
	eng._score_goal(1)
	assert_false(bool(eng.last_goal.get("own_goal", true)),
		"an illegal contest touch became a keeper own goal")
	assert_eq(str(eng.last_goal.get("scorer", "")), attacker.name,
		"the goal did not fall back to the last fair touch")


func test_goal_credit_rejects_an_own_goal_from_an_illegal_touch() -> void:
	var found := MatchPhaseGoalChecks.credit({"scoring": 0, "conceding": 1,
		"own_goal": true, "last_touch_team": 1, "scorer_team": 1,
		"last_touch_fair": false, "phase": "goal"}, {})
	assert_true(found.size() > 0, "an own goal from an illegal touch took the credit")
	assert_eq(str((found[0] as Dictionary).get("id", "")), MatchPhaseGoalChecks.ID_GOAL_CREDIT,
		"the illegal-touch credit breach lost its id")


func test_scatter_inside_the_six_yard_box_keeps_the_ball_out() -> void:
	for side in range(2):
		var eng := _eng(44 + side)
		var own: Vector2 = eng.own_goal_pos(side)
		var spot := own + Vector2(float(eng.attacking_dir(side)) * 4.0, 0.0)
		eng.ball.owner_id = -1
		eng.ball.pos = spot
		eng.ball.vel = Vector2.ZERO
		eng.ball.loose_t = 2.0
		var placed := 0
		for p in eng.players:
			if p.sent_off:
				continue
			_put(p, spot + Vector2(0.3 * float(placed), 0.2))
			placed += 1
			if placed >= 3:
				break
		eng._scatter_loose_crowd()
		var outward: float = float(eng.attacking_dir(side))
		assert_gt(eng.ball.vel.x * outward, 0.0,
			"a six-yard crowd scattered the ball toward the side's own goal")


func test_a_caught_ball_is_released_after_the_short_hold() -> void:
	var eng := _eng(38)
	var gk = _gk(eng, 0)
	for q in eng.players:
		if q.team == 1 and not q.is_gk:
			q.pos = Vector2(eng.L - 2.0, 2.0 + float(q.id % 40))
	var mate = _keeper_outfield(eng, 0)
	mate.pos = gk.pos + Vector2(10.0, 0.0)
	eng.ball.owner_id = gk.id
	eng.ball.pos = gk.pos
	gk.has_ball = true
	gk.action_t = 0.0
	gk.hand_since = eng.clock - 0.8
	eng.brain.on_ball.reset_state()
	eng.brain.on_ball._gk_distribute(gk)
	assert_ne(eng.ball.owner_id, gk.id, "the keeper never released a held ball")


func test_the_short_kick_needs_every_gate() -> void:
	assert_true(MatchKeeperChecks._short_allowed({"short": true, "possession": 0.6,
		"pressure": 0.5, "roll": true, "mate_near": true}),
		"a short kick that met every gate was refused")
	assert_false(MatchKeeperChecks._short_allowed({"short": true, "possession": 0.5,
		"pressure": 0.5, "roll": true, "mate_near": true}),
		"a short kick passed below the possession gate")
	assert_false(MatchKeeperChecks._short_allowed({"short": true, "possession": 0.6,
		"pressure": 1.2, "roll": true, "mate_near": true}),
		"a short kick passed with too much pressure")
	assert_false(MatchKeeperChecks._short_allowed({"short": true, "possession": 0.6,
		"pressure": 0.5, "roll": false, "mate_near": true}),
		"a short kick passed with a failed roll")
	assert_false(MatchKeeperChecks._short_allowed({"short": true, "possession": 0.6,
		"pressure": 0.5, "roll": true, "mate_near": false}),
		"a short kick passed with no outlet")


func test_a_back_pass_is_played_with_the_feet() -> void:
	var played := 0
	for seed_in in range(TRIES):
		var eng := _eng(seed_in + 500)
		var gk = _gk(eng, 0)
		_put(gk, eng.own_goal_pos(0) + Vector2(6.0, 0.0))
		var mate = _keeper_outfield(eng, 0)
		eng.ball.owner_id = -1
		eng.ball.pos = gk.pos + Vector2(0.5, 0.0)
		eng.ball.vel = Vector2(4.0, 0.0)
		eng.ball.last_play_team = 0
		eng.ball.last_play_kind = "kick"
		eng.ball.last_play_id = mate.id
		eng.ball.shot_team = -1
		eng._claim_keeper_window(false)
		if eng.ball.owner_id == gk.id:
			played += 1
			assert_lt(gk.hand_since, 0.0, "the keeper claimed a back pass with his hands")
			assert_ne(str(eng.restart.get("type", "")), "free_kick",
				"the AI whistle-fouled a back pass instead of playing it")
	assert_gt(played, 0, "the keeper never brought a back pass under control with his feet")


func test_the_short_kick_audit_is_clean_under_all_gates() -> void:
	assert_eq(MatchKeeperChecks.audit("release", {"short": true, "possession": 0.6,
		"pressure": 0.5, "roll": true, "mate_near": true}).get("breaches", []).size(), 0,
		"a fully-gated short kick was faulted")
	assert_eq(MatchKeeperChecks.audit("release", {"short": false}).get("breaches", []).size(), 0,
		"a punt was faulted")


func test_the_claim_oracle_is_clean_for_a_legal_catch() -> void:
	var clean := MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": true,
		"saved": true, "restart": "", "indirect": false, "last_team": 1,
		"keeper_team": 0, "last_kind": "kick", "last_id": 900, "keeper_id": 0})
	assert_eq((clean["breaches"] as Array).size(), 0, "a legal catch was faulted")
	var no_hands := MatchKeeperChecks.audit("claim", {"hands_used": false})
	assert_eq((no_hands["breaches"] as Array).size(), 0, "a foot-only touch was faulted")


func test_the_claim_oracle_faults_every_offence() -> void:
	var outside := MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": false,
		"saved": true, "restart": "", "indirect": false, "last_team": 1,
		"keeper_team": 0, "last_kind": "kick", "last_id": 900, "keeper_id": 0})
	assert_eq(str((outside["breaches"] as Array)[0]["id"]), MatchKeeperChecks.ID_AREA,
		"an outside-the-box save was not faulted under the area rule")
	var direct := MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": false,
		"saved": false, "restart": "free_kick", "indirect": false, "last_team": 1,
		"keeper_team": 0, "last_kind": "kick", "last_id": 900, "keeper_id": 0})
	assert_eq((direct["breaches"] as Array).size(), 0, "a direct free kick outside was faulted")
	var back := MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": true,
		"saved": false, "restart": "free_kick", "indirect": true, "last_team": 0,
		"keeper_team": 0, "last_kind": "kick", "last_id": 3, "keeper_id": 0})
	assert_eq((back["breaches"] as Array).size(), 0, "a properly sanctioned back pass was faulted")
	var rehandle := MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": true,
		"saved": false, "restart": "free_kick", "indirect": true, "last_team": 0,
		"keeper_team": 0, "last_kind": "parry", "last_id": 0, "keeper_id": 0})
	assert_eq((rehandle["breaches"] as Array).size(), 0, "a properly sanctioned re-handle was faulted")


func test_the_decide_oracle_only_faults_an_elected_claim() -> void:
	assert_eq((MatchKeeperChecks.audit("decide", {"attempted_illegal": false}).get("breaches", []) as Array).size(),
		0, "a legal decision was faulted")
	assert_eq(str((MatchKeeperChecks.audit("decide", {"attempted_illegal": true}).get("breaches", []) as Array)[0]["id"]),
		MatchKeeperChecks.ID_AVOID, "an illegal elected claim slipped the decide rule")


func test_the_eight_oracle_passes_a_nearer_flag_corner() -> void:
	assert_eq((MatchKeeperChecks.audit("eight", {"hands_used": true, "hand_seconds": 9.0,
		"restart": "corner", "corner_side_ok": true}).get("breaches", []) as Array).size(),
		0, "a correct eight-second corner was faulted")
	assert_eq((MatchKeeperChecks.audit("eight", {"hands_used": false, "hand_seconds": 9.0}).get("breaches", []) as Array).size(),
		0, "a non-hand touch was faulted for time")


func test_the_hold_oracle_passes_a_clean_hold() -> void:
	assert_eq((MatchKeeperChecks.audit("hold", {"holding": true, "stripped": false}).get("breaches", []) as Array).size(),
		0, "a held catch that was not stripped was faulted")
	assert_eq((MatchKeeperChecks.audit("hold", {"holding": false, "stripped": true}).get("breaches", []) as Array).size(),
		0, "an unheld ball was faulted as a strip")


func test_the_keeper_audit_rejects_an_unknown_scope() -> void:
	var report := MatchKeeperChecks.audit("moon", {})
	assert_false(bool(report.get("ok", true)), "an unknown scope reported success")


func test_the_keeper_release_audit_rides_the_distribution() -> void:
	var eng := _eng(41)
	var gk = _gk(eng, 0)
	var style: Dictionary = eng.style_of(0).duplicate()
	style["possession"] = 0.2
	eng.live_style[0] = style
	for q in eng.players:
		if q.team == 1 and not q.is_gk:
			q.pos = Vector2(eng.L - 2.0, 2.0 + float(q.id % 40))
	for q in eng.players:
		if q.team == 0 and not q.is_gk:
			q.pos = gk.pos + Vector2(2.0, 1.0 + float(q.id % 5))
	eng.ball.owner_id = gk.id
	eng.ball.pos = gk.pos
	gk.has_ball = true
	gk.action_t = 0.0
	eng.brain.on_ball.reset_state()
	eng.brain.on_ball._gk_distribute(gk)
	assert_ne(eng.ball.owner_id, gk.id, "a low-possession keeper never punted")


func test_the_keeper_hand_offence_names_each_case() -> void:
	var eng := _eng(42)
	var gk = _gk(eng, 0)
	var mate = _keeper_outfield(eng, 0)
	gk.pos = eng.own_goal_pos(0) + Vector2(6.0, 0.0)
	eng.ball.pos = gk.pos
	eng.ball.last_play_team = 0
	eng.ball.last_play_kind = "kick"
	eng.ball.last_play_id = mate.id
	assert_eq(eng.keeper_hand_offence(gk), "back_pass", "a teammate's kick was not a back pass")
	eng.ball.last_play_kind = "throw_in"
	assert_eq(eng.keeper_hand_offence(gk), "throw_in", "a teammate's throw-in was not read")
	eng.ball.last_play_id = gk.id
	eng.ball.last_play_kind = "kick"
	assert_eq(eng.keeper_hand_offence(gk), "rehandle", "a re-handle was not read")
	eng.ball.last_play_team = 1
	assert_eq(eng.keeper_hand_offence(gk), "", "an opponent's kick was read as a back pass")
	gk.pos = eng.own_goal_pos(0) + Vector2(20.0, 0.0)
	eng.ball.pos = gk.pos
	assert_eq(eng.keeper_hand_offence(gk), "outside_box", "outside the area was not an offence")


const FOUL_DOMAIN := "fouls"
const HANDBALL_DOMAIN := "handball"


func _clear_domains() -> void:
	FoulConstraints.clear()
	HandballConstraints.clear()
	AddedTimeConstraints.clear()
	AttrLiveConstraints.clear()
	MatchMovementConstraints.clear()
	MatchShapeConstraints.clear()
	MatchKeeperChecks.clear()
	ConstraintDomain.clear_log("test_log")


func _foul_breach() -> void:
	FoulConstraints.audit("foul", {
		"advanced": true, "cover": 1, "in_box": false,
		"restart": "penalty", "card": "yellow",
	})


func _handball_breach() -> void:
	HandballConstraints.audit("handball", {
		"keeper": false, "in_box": true, "awarded": true, "restart": "free_kick",
		"pos_x": 0.0, "pos_y": 0.0, "card": "yellow",
		"already_booked": false, "sent_off": false, "defending_dir": 1,
	})


func test_each_domain_keeps_its_own_log() -> void:
	_clear_domains()
	_foul_breach()
	assert_true(not FoulConstraints.breaches().is_empty(), "the foul breach was not logged")
	assert_true(HandballConstraints.breaches().is_empty(), "a foul leaked into the handball log")


func test_clearing_one_domain_keeps_the_other() -> void:
	_clear_domains()
	_foul_breach()
	_handball_breach()
	FoulConstraints.clear()
	assert_true(FoulConstraints.breaches().is_empty(), "the foul log did not clear")
	assert_true(not HandballConstraints.breaches().is_empty(),
		"clearing fouls wiped the handball log")


func test_repeating_a_record_does_not_duplicate() -> void:
	_clear_domains()
	_foul_breach()
	var once := FoulConstraints.breaches().size()
	_foul_breach()
	assert_eq(FoulConstraints.breaches().size(), once, "the same breach was logged twice")


func test_the_log_stays_under_the_cap() -> void:
	_clear_domains()
	var found: Array = []
	for i in range(ConstraintDomain.CAP + 5):
		found.append({"id": "C-TEST-%02d" % i, "detail": "entry %d" % i})
	ConstraintDomain.log_record("test_log", found)
	assert_eq(ConstraintDomain.log_of("test_log").size(), ConstraintDomain.CAP,
		"the shared log exceeded its cap")


func test_unknown_scope_reports_without_logging() -> void:
	_clear_domains()
	var report := FoulConstraints.audit("not_a_scope", {})
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scope guard did not fire")
	assert_true(FoulConstraints.breaches().is_empty(), "a bad scope still logged a breach")


func test_empty_log_record_is_a_no_op() -> void:
	_clear_domains()
	ConstraintDomain.log_record("test_log", [])
	assert_true(ConstraintDomain.log_of("test_log").is_empty(),
		"an empty record still wrote into the shared log")


func test_finish_log_keeps_clean_findings_off_the_log() -> void:
	_clear_domains()
	var report := ConstraintDomain.finish_log("test_log", "open", [], false)
	assert_true(bool(report.get("ok", false)), "a clean finish_log did not report ok")
	assert_true(ConstraintDomain.log_of("test_log").is_empty(),
		"a clean finish_log still wrote a breach")


func test_oracle_doors_expose_breaches_and_clear() -> void:
	_clear_domains()
	assert_true(AddedTimeConstraints.breaches().is_empty(), "added-time door was not empty")
	assert_true(AttrLiveConstraints.breaches().is_empty(), "live-attrs door was not empty")
	assert_true(MatchMovementConstraints.breaches().is_empty(), "movement door was not empty")
	assert_true(MatchShapeConstraints.breaches().is_empty(), "shape door was not empty")
	assert_true(MatchKeeperChecks.breaches().is_empty(), "keeper door was not empty")
	AddedTimeConstraints.clear()
	AttrLiveConstraints.clear()
	MatchMovementConstraints.clear()
	MatchShapeConstraints.clear()
	MatchKeeperChecks.clear()
	assert_true(AddedTimeConstraints.breaches().is_empty(), "added-time clear left a residue")
	assert_true(AttrLiveConstraints.breaches().is_empty(), "live-attrs clear left a residue")
	assert_true(MatchMovementConstraints.breaches().is_empty(), "movement clear left a residue")
	assert_true(MatchShapeConstraints.breaches().is_empty(), "shape clear left a residue")
	assert_true(MatchKeeperChecks.breaches().is_empty(), "keeper clear left a residue")


func test_keeper_fault_paths_still_write_through_the_log_door() -> void:
	_clear_domains()
	var ban := MatchKeeperChecks.audit("claim", {
		"hands_used": true, "in_box": true, "saved": true, "restart": "",
		"indirect": false, "last_team": 0, "keeper_team": 0, "last_kind": "kick",
		"last_id": 3, "keeper_id": 0,
	})
	assert_eq(str((ban.get("breaches", []) as Array)[0]["id"]), MatchKeeperChecks.ID_BAN,
		"a teammate kick save did not fault under the ban rule")
	var rehandle := MatchKeeperChecks.audit("claim", {
		"hands_used": true, "in_box": true, "saved": true, "restart": "",
		"indirect": false, "last_team": 0, "keeper_team": 0, "last_kind": "parry",
		"last_id": 0, "keeper_id": 0,
	})
	assert_eq(str((rehandle.get("breaches", []) as Array)[0]["id"]), MatchKeeperChecks.ID_REHANDLE,
		"a re-handle save did not fault under the rehandle rule")
	var eight := MatchKeeperChecks.audit("eight", {
		"hands_used": true, "hand_seconds": 9.0, "restart": "", "corner_side_ok": false,
	})
	assert_eq(str((eight.get("breaches", []) as Array)[0]["id"]), MatchKeeperChecks.ID_EIGHT,
		"an overtime hold without a corner did not fault")
	var hold := MatchKeeperChecks.audit("hold", {"holding": true, "stripped": true})
	assert_eq(str((hold.get("breaches", []) as Array)[0]["id"]), MatchKeeperChecks.ID_HOLD,
		"a stripped hold did not fault")
	var short := MatchKeeperChecks.audit("release", {
		"short": true, "possession": 0.5, "pressure": 0.5, "roll": true, "mate_near": true,
	})
	assert_eq(str((short.get("breaches", []) as Array)[0]["id"]), MatchKeeperChecks.ID_SHORT,
		"an under-gated short kick did not fault")
	assert_true(not MatchKeeperChecks.breaches().is_empty(),
		"keeper faults never reached the shared log door")


func _goal_tick_engine(seed_in: int, swap: bool) -> MatchEngine:
	var eng := _engine(seed_in)
	eng.phase = "play"
	eng.restart = {}
	eng.ball.owner_id = -1
	if swap:
		eng.half = 2
		for t in range(2):
			eng.teams[t]["dir"] *= -1
	eng.phase_audit = {"phase": "play", "half": eng.half, "home": 0, "away": 0,
		"goal_conceded_by": -1, "sent_off": []}
	return eng


func _goal_net_metrics(eng: MatchEngine, conceded: int) -> Dictionary:
	var line: float = eng.own_goal_pos(conceded).x
	var out_dir: float = -float(eng.attacking_dir(conceded))
	var pos: Vector2 = eng.ball.pos
	return {
		"line": line, "out_dir": out_dir,
		"depth": (pos.x - line) * out_dir,
		"lateral": pos.y - MatchPitchSheet.W * 0.5,
		"max_depth": MatchPitchSheet.GOAL_D - MatchPitchSheet.GOAL_NET_INSET,
		"half_width": MatchPitchSheet.GOAL_W * 0.5 - MatchPitchSheet.GOAL_NET_INSET,
	}


func test_the_goal_net_oracle_faults_a_ball_past_the_back_net() -> void:
	for conceded in [0, 1]:
		for swap in [false, true]:
			var eng := _goal_tick_engine(7200 + conceded, swap)
			eng.phase = "goal"
			eng.last_goal = {"team": 1 - conceded, "conceded_by": conceded}
			var line: float = eng.own_goal_pos(conceded).x
			var out_dir: float = -float(eng.attacking_dir(conceded))
			eng.ball.pos = Vector2(line + out_dir * (MatchPitchSheet.GOAL_D + 0.5),
				MatchPitchSheet.W * 0.5)
			eng.ball.vel = Vector2(out_dir * 4.0, 0.0)
			eng.ball.z = 0.0
			MatchPhaseConstraints.clear()
			var report := MatchPhaseConstraints.audit("goal_net", eng)
			assert_true(_ids(report).has(MatchPhaseConstraints.ID_GOAL_NET),
				"conceded %d swap %s escaped the back net" % [conceded, str(swap)])


func test_the_goal_net_oracle_faults_a_ball_past_the_side_net() -> void:
	var eng := _goal_tick_engine(7202, false)
	eng.phase = "goal"
	eng.last_goal = {"team": 0, "conceded_by": 1}
	var line: float = eng.own_goal_pos(1).x
	eng.ball.pos = Vector2(line + 0.8,
		MatchPitchSheet.W * 0.5 + MatchPitchSheet.GOAL_W * 0.5 + 0.3)
	eng.ball.vel = Vector2.ZERO
	eng.ball.z = 0.0
	var report := MatchPhaseConstraints.audit("goal_net", eng)
	assert_true(_ids(report).has(MatchPhaseConstraints.ID_GOAL_NET),
		"a ball past the side net slipped")
	eng.ball.pos = Vector2(line + 0.8,
		MatchPitchSheet.W * 0.5 + MatchPitchSheet.GOAL_W * 0.5 - MatchPitchSheet.GOAL_NET_INSET)
	eng.ball.vel = Vector2(0.0, 5.0)
	assert_true(_ids(MatchPhaseConstraints.audit("goal_net", eng))
		.has(MatchPhaseConstraints.ID_GOAL_NET), "a ball driving into the side net slipped")


func test_the_goal_net_oracle_faults_a_ball_off_the_turf_or_out_the_mouth() -> void:
	var eng := _goal_tick_engine(7203, false)
	eng.phase = "goal"
	eng.last_goal = {"team": 0, "conceded_by": 1}
	var centre: float = MatchPitchSheet.W * 0.5
	eng.ball.pos = Vector2(eng.L + 0.8, centre)
	eng.ball.vel = Vector2.ZERO
	eng.ball.z = 0.4
	assert_true(_ids(MatchPhaseConstraints.audit("goal_net", eng))
		.has(MatchPhaseConstraints.ID_GOAL_NET), "a ball off the turf slipped")
	eng.ball.z = 0.0
	eng.ball.pos = Vector2(eng.L - 0.2, centre)
	assert_true(_ids(MatchPhaseConstraints.audit("goal_net", eng))
		.has(MatchPhaseConstraints.ID_GOAL_NET), "a ball back out the mouth slipped")
	eng.ball.pos = Vector2(eng.L + MatchPitchSheet.GOAL_D - MatchPitchSheet.GOAL_NET_INSET,
		centre)
	eng.ball.vel = Vector2(5.0, 0.0)
	assert_true(_ids(MatchPhaseConstraints.audit("goal_net", eng))
		.has(MatchPhaseConstraints.ID_GOAL_NET), "a ball driving into the back net slipped")
	eng.ball.pos = Vector2(eng.L, centre)
	eng.ball.vel = Vector2(-5.0, 0.0)
	assert_true(_ids(MatchPhaseConstraints.audit("goal_net", eng))
		.has(MatchPhaseConstraints.ID_GOAL_NET), "a ball driving back onto the pitch slipped")


func test_the_goal_net_oracle_is_silent_inside_the_net() -> void:
	var eng := _goal_tick_engine(7204, false)
	eng.phase = "goal"
	eng.last_goal = {"team": 0, "conceded_by": 1}
	eng.ball.pos = Vector2(eng.L + 0.8, MatchPitchSheet.W * 0.5 + 0.4)
	eng.ball.vel = Vector2(1.5, 0.5)
	eng.ball.z = 0.0
	var report := MatchPhaseConstraints.audit("goal_net", eng)
	assert_true(bool(report.get("ok", false)),
		"a clean net position reported %s" % JSON.stringify(_ids(report)))
	var outside := _goal_tick_engine(7205, false)
	outside.phase = "play"
	assert_true(_ids(MatchPhaseConstraints.audit("goal_net", outside))
		.has(MatchPhaseConstraints.ID_GOAL_NET), "a goal-net audit outside the goal phase slipped")


func test_a_goal_clamps_a_shot_inside_the_net_on_the_scoring_tick() -> void:
	var half_width: float = MatchPitchSheet.GOAL_W * 0.5 - MatchPitchSheet.GOAL_NET_INSET
	for conceded in [0, 1]:
		for swap in [false, true]:
			var eng := _goal_tick_engine(7210 + conceded, swap)
			var line: float = eng.own_goal_pos(conceded).x
			var out_dir: float = -float(eng.attacking_dir(conceded))
			eng.ball.pos = Vector2(line + out_dir * 0.05,
				MatchPitchSheet.W * 0.5 + half_width + 0.4)
			eng.ball.vel = Vector2(out_dir * 28.0, 7.0)
			eng.ball.z = 0.6
			eng.ball.vz = 2.5
			eng.ball.spin = 4.0
			eng._score_goal(conceded)
			assert_eq(eng.phase, "goal", "the goal did not enter the goal phase")
			assert_almost_eq(eng.ball.z, 0.0, 0.0001, "the goal ball stayed off the turf")
			assert_almost_eq(eng.ball.vz, 0.0, 0.0001, "the goal ball kept vertical speed")
			assert_almost_eq(eng.ball.spin, 0.0, 0.0001, "the goal ball kept spin")
			var metrics := _goal_net_metrics(eng, conceded)
			assert_between(float(metrics["depth"]), 0.0,
				float(metrics["max_depth"]) + 0.001,
				"the scoring tick left the net depth")
			assert_between(float(metrics["lateral"]), -half_width - 0.001,
				half_width + 0.001, "the scoring tick left the net width")
			assert_false(_breach_ids().has(MatchPhaseConstraints.ID_GOAL_NET),
				"the scoring tick reported %s" % JSON.stringify(_breach_ids()))


func test_a_goal_retains_twenty_percent_speed_and_catches_an_own_goal() -> void:
	var eng := _goal_tick_engine(7215, false)
	eng.ball.pos = Vector2(eng.L + 0.4, MatchPitchSheet.W * 0.5 - 2.0)
	eng.ball.vel = Vector2(30.0, -4.0)
	eng._score_goal(1)
	assert_almost_eq(eng.ball.vel.x, 6.0, 0.0001, "the scoring tick lost the 20% speed share")
	assert_almost_eq(eng.ball.vel.y, -0.8, 0.0001, "the scoring tick lost the side velocity share")
	var defender = _outfield(eng, 1)
	var own := _goal_tick_engine(7216, false)
	own.ball.pos = Vector2(own.L + 2.4, MatchPitchSheet.W * 0.5 + 2.0)
	own.ball.vel = Vector2(26.0, 2.0)
	own.ball.last_touch_id = defender.id
	own.ball.last_touch_team = 1
	own.ball.last_touch_fair = true
	own._score_goal(1)
	assert_true(bool(own.last_goal.get("own_goal", false)), "the own goal lost its mark")
	assert_between(float(_goal_net_metrics(own, 1)["depth"]), 0.0,
		float(_goal_net_metrics(own, 1)["max_depth"]) + 0.001,
		"the own goal escaped the net")
	assert_false(_breach_ids().has(MatchPhaseConstraints.ID_GOAL_NET),
		"the own goal reported %s" % JSON.stringify(_breach_ids()))


func test_a_fast_shot_over_the_goal_line_is_caught_by_the_net() -> void:
	for swap_case in [false, true]:
		var swap: bool = bool(swap_case)
		for shooting in range(2):
			var eng := _goal_tick_engine(7220, swap)
			var conceded: int = 1 - shooting
			var scorer = _outfield(eng, shooting)
			var goal: Vector2 = eng.target_goal_pos(shooting)
			var out_dir: float = -float(eng.attacking_dir(conceded))
			eng.ball.pos = Vector2(goal.x + out_dir * 0.4, MatchPitchSheet.W * 0.5)
			eng.ball.vel = Vector2(out_dir * 32.0, 4.0)
			eng.ball.z = 0.3
			eng.ball.vz = 0.0
			eng.ball.shot_team = shooting
			eng.ball.shot_time = eng.clock
			eng.ball.planned_goal = true
			eng.ball.last_touch_id = scorer.id
			eng.ball.last_touch_team = shooting
			eng._check_rules()
			assert_eq(eng.phase, "goal", "swap %s side %d did not score" % [str(swap), shooting])
			assert_eq(int(eng.last_goal.get("team", -1)), shooting,
				"the goal was credited to the wrong side")
			var metrics := _goal_net_metrics(eng, conceded)
			assert_between(float(metrics["depth"]), 0.0,
				float(metrics["max_depth"]) + 0.001,
				"the shot escaped the net depth")
			assert_between(float(metrics["lateral"]), -float(metrics["half_width"]) - 0.001,
				float(metrics["half_width"]) + 0.001, "the shot escaped the net width")
			assert_false(_breach_ids().has(MatchPhaseConstraints.ID_GOAL_NET),
				"the shot reported %s" % JSON.stringify(_breach_ids()))


func test_the_goal_phase_ball_rebounds_off_the_back_net_and_settles() -> void:
	var eng := _goal_tick_engine(7230, false)
	eng.ball.pos = Vector2(eng.L + 0.2, MatchPitchSheet.W * 0.5)
	eng.ball.vel = Vector2(30.0, 0.0)
	eng._score_goal(1)
	var max_depth: float = MatchPitchSheet.GOAL_D - MatchPitchSheet.GOAL_NET_INSET
	var bounced := false
	var deepest := 0.0
	var ticks := 0
	while eng.phase == "goal" and ticks < 400:
		var before_x: float = eng.ball.vel.x
		eng.tick()
		ticks += 1
		if eng.phase != "goal":
			break
		deepest = maxf(deepest, (eng.ball.pos.x - eng.L) * 1.0)
		if before_x > 0.0 and eng.ball.vel.x <= 0.0:
			bounced = true
			assert_almost_eq(absf(eng.ball.vel.x), absf(before_x) * 0.25, 0.25,
				"the back rebound was not damped at 25%")
		assert_almost_eq(eng.ball.z, 0.0, 0.0001, "the goal ball left the turf on tick %d" % ticks)
		assert_almost_eq(eng.ball.spin, 0.0, 0.0001,
			"the goal ball kept spin on tick %d" % ticks)
	assert_true(bounced, "the shot never struck the back net")
	assert_lte(deepest, max_depth + 0.001, "the ball passed the back net")
	assert_eq(eng.phase, "restart", "the celebration did not end at the kickoff")
	assert_false(_breach_ids().has(MatchPhaseConstraints.ID_GOAL_NET),
		"the goal phase reported %s" % JSON.stringify(_breach_ids()))


func test_the_goal_phase_ball_rebounds_off_the_side_net() -> void:
	var eng := _goal_tick_engine(7231, true)
	var conceded := 1
	var goal: Vector2 = eng.own_goal_pos(conceded)
	var out_dir: float = -float(eng.attacking_dir(conceded))
	var centre: float = MatchPitchSheet.W * 0.5
	var half_width: float = MatchPitchSheet.GOAL_W * 0.5 - MatchPitchSheet.GOAL_NET_INSET
	eng.ball.pos = Vector2(goal.x + out_dir * 0.4, centre + half_width - 0.15)
	eng.ball.vel = Vector2(0.0, 28.0)
	eng._score_goal(conceded)
	var bounced := false
	var widest := 0.0
	var ticks := 0
	while eng.phase == "goal" and ticks < 120:
		var before_y: float = eng.ball.vel.y
		eng.tick()
		ticks += 1
		if eng.phase != "goal":
			break
		widest = maxf(widest, absf(eng.ball.pos.y - centre))
		if before_y > 0.0 and eng.ball.vel.y <= 0.0:
			bounced = true
			assert_almost_eq(absf(eng.ball.vel.y), absf(before_y) * 0.25, 0.25,
				"the side rebound was not damped at 25%")
	assert_true(bounced, "the shot never struck the side net")
	assert_lte(widest, half_width + 0.001, "the ball passed the side net")
	assert_false(_breach_ids().has(MatchPhaseConstraints.ID_GOAL_NET),
		"the side net reported %s" % JSON.stringify(_breach_ids()))


func test_the_goal_phase_mouth_guard_stops_a_rebound_at_the_goal_line() -> void:
	for conceded in [0, 1]:
		var eng := _goal_tick_engine(7240 + conceded, false)
		eng.phase = "goal"
		eng.last_goal = {"team": 1 - conceded, "conceded_by": conceded}
		var goal: Vector2 = eng.own_goal_pos(conceded)
		var out_dir: float = -float(eng.attacking_dir(conceded))
		var incoming := Vector2(-out_dir * 60.0, 8.0)
		eng.ball.pos = Vector2(goal.x + out_dir * 0.01, MatchPitchSheet.W * 0.5 + 1.0)
		eng.ball.vel = incoming
		eng.ball.z = 0.0
		var speed: float = incoming.length()
		var ns: float = maxf(0.0, speed - (0.95 + 0.055 * speed) * (1.0 / 60.0))
		var scaled := incoming.normalized() * ns
		eng._ball_physics(1.0 / 60.0, true)
		assert_almost_eq((eng.ball.pos.x - goal.x) * out_dir, 0.0, 0.0001,
			"the mouth guard left the goal line")
		assert_almost_eq(eng.ball.vel.x, 0.0, 0.0001,
			"the mouth guard kept pitch-ward speed")
		assert_almost_eq(eng.ball.vel.y, scaled.y * 0.45, 0.001,
			"the mouth guard lost the lateral damping")


func test_a_goal_phase_without_a_recorded_conceding_side_uses_the_nearest_end() -> void:
	for at_left in [true, false]:
		var eng := _goal_tick_engine(7250, false)
		eng.phase = "goal"
		eng.last_goal = {}
		var line: float = 0.0 if at_left else eng.L
		var out_dir: float = -1.0 if at_left else 1.0
		eng.ball.pos = Vector2(line + out_dir * (MatchPitchSheet.GOAL_D + 1.0),
			MatchPitchSheet.W * 0.5)
		eng.ball.vel = Vector2(out_dir * 12.0, 0.0)
		eng._ball_physics(1.0 / 60.0, true)
		var depth: float = (eng.ball.pos.x - line) * out_dir
		assert_between(depth, 0.0,
			MatchPitchSheet.GOAL_D - MatchPitchSheet.GOAL_NET_INSET + 0.001,
			"the fallback net did not contain the ball")
		assert_false(_ids(MatchPhaseConstraints.audit("goal_net", eng))
			.has(MatchPhaseConstraints.ID_GOAL_NET), "the fallback containment reported a breach")


func test_an_end_of_period_penalty_goal_is_caught_by_the_net() -> void:
	var eng := _goal_tick_engine(7260, true)
	var taker = _outfield(eng, 0)
	eng.half = 2
	eng.added[1] = 60.0
	eng.clock = 5461.0
	eng.end_of_period_kick = true
	eng.period_penalty_team = 0
	eng.period_penalty_taker_id = taker.id
	eng.ball.pos = Vector2(-0.5, MatchPitchSheet.W * 0.5 - 1.0)
	eng.ball.vel = Vector2(-30.0, 5.0)
	eng.ball.planned_goal = true
	eng.ball.last_touch_id = taker.id
	eng.ball.last_touch_team = 0
	eng._resolve_period_goal_line()
	var conceded := 1
	var metrics := _goal_net_metrics(eng, conceded)
	assert_eq(str(eng.period_completion), "goal", "the period penalty did not finish as a goal")
	assert_between(float(metrics["depth"]), 0.0, float(metrics["max_depth"]) + 0.001,
		"the period penalty escaped the net depth")
	assert_between(float(metrics["lateral"]), -float(metrics["half_width"]) - 0.001,
		float(metrics["half_width"]) + 0.001, "the period penalty escaped the net width")
	assert_almost_eq(eng.ball.z, 0.0, 0.0001, "the period penalty ball left the turf")
	assert_false(_breach_ids().has(MatchPhaseConstraints.ID_GOAL_NET),
		"the period penalty reported %s" % JSON.stringify(_breach_ids()))


func test_seeded_goal_phases_keep_the_ball_inside_the_net() -> void:
	var rng := RandomNumberGenerator.new()
	var rebound_seeds := 0
	for seed in range(1, 13):
		rng.seed = seed
		var conceded := seed % 2
		var swap := seed % 3 == 0
		var eng := _goal_tick_engine(7400 + seed, swap)
		var goal: Vector2 = eng.own_goal_pos(conceded)
		var out_dir: float = -float(eng.attacking_dir(conceded))
		var speed: float = rng.randf_range(18.0, 34.0)
		var angle: float = rng.randf_range(-0.45, 0.45)
		var incoming := Vector2(out_dir * speed, speed * sin(angle))
		var y: float = MatchPitchSheet.W * 0.5 + rng.randf_range(-3.4, 3.4)
		var start_depth: float = rng.randf_range(0.0, 0.4)
		eng.ball.pos = Vector2(goal.x + out_dir * start_depth, y)
		eng.ball.vel = incoming
		eng.ball.z = rng.randf_range(0.0, 0.8)
		eng.ball.vz = rng.randf_range(0.0, 2.0)
		eng.ball.spin = rng.randf_range(-3.0, 3.0)
		var own := seed % 5 == 0
		if own:
			var defender = _outfield(eng, conceded)
			eng.ball.last_touch_id = defender.id
			eng.ball.last_touch_team = conceded
		else:
			var attacker = _outfield(eng, 1 - conceded)
			eng.ball.last_touch_id = attacker.id
			eng.ball.last_touch_team = 1 - conceded
		eng.ball.last_touch_fair = true
		eng._score_goal(conceded)
		assert_eq(bool(eng.last_goal.get("own_goal", false)), own,
			"seed %d lost its own-goal mark" % seed)
		var max_depth: float = MatchPitchSheet.GOAL_D - MatchPitchSheet.GOAL_NET_INSET
		var half_width: float = MatchPitchSheet.GOAL_W * 0.5 - MatchPitchSheet.GOAL_NET_INSET
		var centre: float = MatchPitchSheet.W * 0.5
		var rebounded := false
		var ticks := 0
		while eng.phase == "goal" and ticks < 400:
			var before_v: float = eng.ball.vel.x * out_dir
			eng.tick()
			ticks += 1
			if eng.phase != "goal":
				break
			if before_v > 0.0 and eng.ball.vel.x * out_dir < 0.0:
				rebounded = true
			var depth: float = (eng.ball.pos.x - goal.x) * out_dir
			var lateral: float = eng.ball.pos.y - centre
			assert_between(depth, 0.0, max_depth + 0.001,
				"seed %d depth %.3f left the net" % [seed, depth])
			assert_between(lateral, -half_width - 0.001, half_width + 0.001,
				"seed %d width %.3f left the net" % [seed, lateral])
			assert_almost_eq(eng.ball.z, 0.0, 0.0001, "seed %d left the turf" % seed)
			assert_almost_eq(eng.ball.spin, 0.0, 0.0001, "seed %d kept spin" % seed)
		if rebounded:
			rebound_seeds += 1
		assert_eq(eng.phase, "restart", "seed %d did not reach the kickoff" % seed)
		assert_false(_breach_ids().has(MatchPhaseConstraints.ID_GOAL_NET),
			"seed %d reported %s" % [seed, JSON.stringify(_breach_ids())])
	assert_gt(rebound_seeds, 0, "no seeded goal phase produced a net rebound")
