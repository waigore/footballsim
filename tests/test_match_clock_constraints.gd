extends GdToolsTest


const PLANT_PATH := "res://data/match_clock_plants.json"
const REGISTRY := "res://data/match_clock_constraints.json"
const ADDED_PLANT_PATH := "res://data/added_time_plants.json"
const ADDED_REGISTRY := "res://data/added_time_constraints.json"


func before_all() -> void:
	MatchClockConstraints.assert_on_breach = false
	MatchClockConstraints.enabled = true
	MatchClockConstraints.clear()
	AddedTimeConstraints.assert_on_breach = false


func after_all() -> void:
	MatchClockConstraints.enabled = false
	MatchClockConstraints.assert_on_breach = false
	MatchClockConstraints.clear()
	AddedTimeConstraints.assert_on_breach = false


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _breach_ids() -> Array:
	var out: Array = []
	for item in MatchClockConstraints.breaches():
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _engine(seed: int) -> MatchEngine:
	MatchClockConstraints.clear()
	MatchClockConstraints.enabled = true
	return MatchEngine.new(seed)


func _outfield(eng: MatchEngine, t: int):
	for p in eng.players:
		if p.team == t and not p.is_gk and not p.sent_off:
			return p
	return null


func _penalty_spot(eng: MatchEngine, team: int) -> Vector2:
	return Vector2(eng.L - eng.PEN_D if eng.teams[team]["dir"] == 1 else eng.PEN_D, eng.W * 0.5)


func test_the_taker_is_the_best_scored_for_outfield_player() -> void:
	var eng := _engine(8110)
	var best = null
	var best_score := -1.0
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			var s := eng.penalty_taker_score(p)
			if s > best_score:
				best_score = s
				best = p
	var taker = eng._best_penalty_taker(0)
	assert_not_null(taker, "the side named no penalty taker")
	assert_eq(taker.id, best.id, "the penalty taker was not the best-scored outfielder")
	assert_almost_eq(eng.penalty_taker_score(taker), best_score, 0.0001,
		"the published taker score drifted from the picked taker")


func test_the_tactics_board_offers_no_penalty_routine() -> void:
	var t := Tactics.from_team(TeamData.get_team("ENG-MUN1"))
	assert_false(t.set_pieces.has("penalty"),
		"the retired penalty routine key is still on the tactics board")
	assert_false(t.to_dict()["set_pieces"].has("penalty"),
		"the retired penalty routine key survives a snapshot")


func _end_period_engine(seed: int) -> MatchEngine:
	var eng := _engine(seed)
	eng.half = 1
	eng.added[0] = 40.0
	eng.clock = 2700.0 + 45.0
	eng.phase = "play"
	eng._start_restart("penalty", 0, _penalty_spot(eng, 0))
	eng._execute_restart()
	eng.period_penalty_take_clock = eng.clock - 1.0
	return eng


func test_the_kick_completes_when_the_ball_goes_over_the_sideline() -> void:
	var eng := _end_period_engine(8201)
	eng.ball.owner_id = -1
	eng.ball.pos = Vector2(eng.L * 0.5, -0.1)
	eng.ball.vel = Vector2(0.0, -6.0)
	eng._resolve_period_penalty()
	assert_eq(eng.period_completion, "out", "a ball over the sideline did not end the kick")
	assert_eq(eng.phase, "half_time", "the half did not close on the out-of-play kick")


func test_the_kick_completes_when_the_ball_stops() -> void:
	var eng := _end_period_engine(8202)
	eng.ball.owner_id = -1
	eng.ball.pos = Vector2(eng.L - 3.0, eng.W * 0.5)
	eng.ball.vel = Vector2.ZERO
	eng.ball.z = 0.0
	eng._resolve_period_penalty()
	assert_eq(eng.period_completion, "stopped", "a stopped ball did not end the kick")


func test_a_defender_claim_ends_the_kick_at_once() -> void:
	var eng := _end_period_engine(8203)
	var defender = _outfield(eng, 1)
	eng.ball.owner_id = defender.id
	eng.ball.pos = Vector2(eng.L - 6.0, eng.W * 0.5)
	eng._resolve_period_penalty()
	assert_eq(eng.period_completion, "touch", "a defender's touch did not end the kick")
	assert_false(eng.taker_second_touch, "a defender's touch was read as the taker's second")
	assert_eq(eng.phase, "half_time", "the half did not close on the defender's touch")


func test_a_taker_second_touch_at_the_end_ban_counts_as_a_touch_and_no_goal() -> void:
	var eng := _end_period_engine(8204)
	var taker = eng.by_id.get(eng.period_penalty_taker_id, null)
	assert_not_null(taker, "the end-of-period kick named no taker")
	eng.ball.owner_id = taker.id
	eng.ball.pos = taker.pos
	eng._resolve_period_penalty()
	assert_eq(eng.period_completion, "touch", "the taker's second touch did not end the kick")
	assert_true(eng.taker_second_touch, "the taker's second touch was not recorded")
	assert_false(eng.period_goal_by_taker, "a goal was credited from the taker's second touch")
	assert_eq(eng.phase, "half_time", "the half did not close on the double touch")


func test_the_kick_completes_when_the_ball_is_played_by_an_attacker() -> void:
	var eng := _end_period_engine(8205)
	var mate = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk and p.id != eng.period_penalty_taker_id:
			mate = p
			break
	assert_not_null(mate, "the side had no second outfielder")
	eng.ball.owner_id = -1
	eng.ball.pos = mate.pos
	eng.ball.vel = Vector2.ZERO
	eng.ball.z = 0.2
	eng.ball.vz = 0.0
	eng._resolve_period_penalty()
	assert_eq(eng.period_completion, "touch", "an attacker's touch did not end the kick")


func test_a_shot_over_the_goal_line_off_target_completes_as_out() -> void:
	var eng := _end_period_engine(8206)
	eng.ball.owner_id = -1
	eng.ball.pos = Vector2(eng.L + 0.5, eng.W * 0.5 + eng.GOAL_W)
	eng.ball.vel = Vector2(10.0, 0.0)
	eng.ball.z = 0.5
	eng.ball.planned_goal = false
	eng._resolve_period_penalty()
	assert_true(eng.period_completion == "out" or eng.period_completion == "goal",
		"a ball past the goal line outside the posts did not complete")
	assert_eq(eng.period_completion, "out", "an off-target ball past the line was a goal")


func test_a_high_ball_over_the_bar_completes_as_out() -> void:
	var eng := _end_period_engine(8207)
	eng.ball.owner_id = -1
	eng.ball.pos = Vector2(eng.L + 0.5, eng.W * 0.5)
	eng.ball.vel = Vector2(10.0, 0.0)
	eng.ball.z = eng.GOAL_H + 0.5
	eng.ball.planned_goal = false
	eng._resolve_period_penalty()
	assert_eq(eng.period_completion, "out", "a ball over the bar did not complete as out")


func test_a_keeper_parry_ends_the_kick_with_no_rebound() -> void:
	var eng := _end_period_engine(8208)
	var gk = eng._gk_of(1)
	assert_not_null(gk, "the defending side fielded no keeper")
	gk.pos = Vector2(eng.L - 0.5, eng.W * 0.5)
	gk.sent_off = false
	eng.ball.owner_id = -1
	eng.ball.planned_goal = false
	eng.ball.shot_team = 0
	eng.ball.shot_saved = false
	eng.ball.z = 0.9
	eng.ball.vz = 0.0
	var parried := false
	for i in range(200):
		eng.ball.pos = Vector2(eng.L - 0.6, eng.W * 0.5)
		eng.ball.vel = Vector2(2.0, 0.0)
		if eng._parry_period_kick(1, false):
			parried = true
			break
	assert_true(parried, "a keeper on the line parried nothing in 200 attempts")
	assert_gte(int(gk.stats["saves"]), 1, "the parry was not credited as a save")
	assert_eq(eng.ball.shot_saved, true, "the parried ball was not marked saved")


func test_the_period_tracking_resets_when_the_second_half_starts() -> void:
	var eng := _engine(8209)
	eng.half = 1
	eng.added[0] = 40.0
	eng.clock = 2700.0 + 45.0
	eng.phase = "play"
	eng.penalty_awarded_period = true
	eng.taker_second_touch = true
	eng.period_completion = "goal"
	eng.phase = "half_time"
	eng.begin_second_half()
	assert_false(eng.penalty_awarded_period, "the award flag carried into the second half")
	assert_false(eng.taker_second_touch, "the second-touch flag carried into the second half")
	assert_eq(eng.period_completion, "", "the completion carried into the second half")


func test_the_registry_reads_four_predicates() -> void:
	var counts := MatchClockConstraints.registry_counts()
	assert_eq(int(counts["total"]), 4, "the registry should hold four predicates")
	assert_eq(int(counts["checked"]), 4, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(MatchClockConstraints.checked_ids().size(), 4, "four predicates run at the oracle")


func test_a_penalty_on_the_limit_is_taken_before_the_whistle() -> void:
	var eng := _engine(8101)
	var team := 0
	eng.phase = "play"
	eng.half = 1
	eng.added[0] = 40.0
	eng.clock = 2700.0 + 39.5
	eng._start_restart("penalty", team, _penalty_spot(eng, team))
	assert_true(eng.end_of_period_kick == false, "the penalty was already end-of-period")
	eng.clock = 2700.0 + 40.5
	eng.tick()
	assert_eq(eng.phase, "restart", "the whistle beat the penalty")
	assert_true(eng.period_extension, "the period was not extended for the penalty")
	assert_false(_breach_ids().has(MatchClockConstraints.ID_PENDING),
		"a pending penalty tripped C-CLOCK-01")
	var guard := 0
	while eng.phase == "restart" and guard < 600:
		eng.tick()
		guard += 1
	assert_true(eng.end_of_period_kick or eng.phase != "restart",
		"the penalty never left the restart")
	assert_true(eng.penalty_taken_period, "the penalty was never taken")


func test_a_saved_end_of_period_kick_has_no_follow_up() -> void:
	var eng := _engine(8102)
	eng.half = 1
	eng.added[0] = 40.0
	eng.clock = 2700.0 + 45.0
	eng.phase = "play"
	var taker = _outfield(eng, 0)
	eng._start_restart("penalty", 0, _penalty_spot(eng, 0))
	eng._execute_restart()
	assert_true(eng.end_of_period_kick, "the kick was not an end-of-period kick")
	eng.period_penalty_take_clock = eng.clock - 1.0
	eng.ball.pos = Vector2(eng.L - 0.2, eng.W * 0.5)
	eng.ball.vel = Vector2(6.0, 0.0)
	eng.ball.z = 0.4
	eng.ball.vz = 0.0
	eng.ball.planned_goal = false
	eng.ball.shot_team = 0
	eng.ball.last_touch_id = taker.id if taker != null else -1
	eng.ball.last_touch_team = 0
	for i in range(120):
		if eng.end_of_period_kick == false:
			break
		eng._tick_period_penalty(1.0 / 60.0)
	assert_eq(eng.phase, "half_time", "the saved end-of-period kick did not end the half")
	assert_true(eng.period_completion in ["stopped", "out", "touch", "goal"],
		"the period ended with a bad completion '%s'" % eng.period_completion)
	MatchClockConstraints.audit("period_end", eng)
	assert_false(_breach_ids().has(MatchClockConstraints.ID_COMPLETION),
		"the saved kick tripped C-CLOCK-03")


func test_a_scored_end_of_period_kick_ends_the_period_with_no_kickoff() -> void:
	var eng := _engine(8103)
	eng.half = 2
	eng.added[1] = 30.0
	eng.clock = 5400.0 + 35.0
	eng.phase = "play"
	eng._start_restart("penalty", 0, _penalty_spot(eng, 0))
	eng._execute_restart()
	eng.period_penalty_take_clock = eng.clock - 1.0
	var before: int = int(eng.score[0])
	eng.ball.pos = Vector2(eng.L - 0.2, eng.W * 0.5)
	eng.ball.vel = Vector2(30.0, 0.0)
	eng.ball.z = 0.9
	eng.ball.vz = 0.0
	eng.ball.planned_goal = true
	eng.ball.shot_team = 0
	eng.ball.last_touch_id = eng.period_penalty_taker_id
	eng.ball.last_touch_team = 0
	for i in range(30):
		if eng.end_of_period_kick == false:
			break
		eng._tick_period_penalty(1.0 / 60.0)
	assert_gte(int(eng.score[0]), before + 1, "the end-of-period goal was not scored")
	assert_eq(eng.period_completion, "goal", "the goal was not the completion")
	assert_false(eng.kickoff_after_period_goal, "a kick-off followed the end-of-period goal")
	assert_eq(eng.phase, "full_time", "the goal did not end the match")
	MatchClockConstraints.audit("period_end", eng)
	assert_false(_breach_ids().has(MatchClockConstraints.ID_COMPLETION),
		"the goal completion tripped C-CLOCK-03")


func test_the_taker_cannot_play_the_ball_twice() -> void:
	var eng := _engine(8104)
	eng.phase = "play"
	eng.clock = 1000.0
	eng._start_restart("penalty", 0, _penalty_spot(eng, 0))
	eng._execute_restart()
	assert_true(eng.penalty_live, "the drawn penalty was not live")
	var taker = eng.by_id.get(eng.penalty_live_taker_id, null)
	assert_not_null(taker, "the live penalty named no taker")
	var spot: Vector2 = taker.pos
	eng.ball.owner_id = taker.id
	eng.ball.pos = spot
	var again := eng._penalty_touch_by(taker)
	assert_true(again, "the taker's second touch was allowed")
	assert_true(eng.penalty_double_pending, "the second touch did not trip the guard")
	eng._flush_penalty_double_touch()
	assert_true(eng.taker_second_touch, "the second touch was not recorded")
	eng.half = 1
	eng.added[0] = 40.0
	eng.clock = 2700.0 + 45.0
	eng.phase = "play"
	eng.period_completion = "touch"
	eng.period_penalty_taker_id = taker.id
	eng.period_goal_by_taker = false
	var report := MatchClockConstraints.audit("period_end", eng)
	assert_false(_ids(report).has(MatchClockConstraints.ID_DOUBLE),
		"a second touch without a goal tripped C-CLOCK-04")


func test_a_second_touch_goal_trips_the_double_fact() -> void:
	var report := MatchClockConstraints.replay([
		{"phase": "full_time", "taken": true, "second_touch": true,
			"completion": "goal", "goal_by_taker": true}])
	assert_true(_ids(report).has(MatchClockConstraints.ID_DOUBLE),
		"a second-touch goal did not trip C-CLOCK-04")


func test_a_pending_penalty_at_full_time_trips_the_first_fact() -> void:
	var report := MatchClockConstraints.replay([
		{"phase": "full_time", "awarded": true, "taken": false, "end_kick": true}])
	assert_true(_ids(report).has(MatchClockConstraints.ID_PENDING),
		"a period that ended on a pending penalty was not caught")


func test_an_extension_that_moves_the_board_trips_the_second_fact() -> void:
	var report := MatchClockConstraints.replay([
		{"phase": "play", "extension": true, "clock": 2760.0, "limit": 2750.0,
			"added": 50.0, "extension_added": 40.0}])
	assert_true(_ids(report).has(MatchClockConstraints.ID_LIMIT),
		"an extension that moved the added-time board was not caught")


func test_an_early_end_on_an_extension_trips_the_second_fact() -> void:
	var report := MatchClockConstraints.replay([
		{"phase": "play", "extension": true, "clock": 2740.0, "limit": 2750.0,
			"added": 40.0, "extension_added": 40.0}])
	assert_true(_ids(report).has(MatchClockConstraints.ID_LIMIT),
		"an extension that ended before the limit was not caught")


func test_an_unknown_scope_fails_closed() -> void:
	var eng := _engine(8105)
	var report := MatchClockConstraints.audit("moon", eng)
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")


func test_the_oracle_stays_off_unless_enabled() -> void:
	MatchClockConstraints.enabled = false
	MatchClockConstraints.clear()
	var eng := MatchEngine.new(17)
	eng.phase = "full_time"
	eng.penalty_awarded_period = true
	var report := MatchClockConstraints.audit("tick", eng)
	assert_true(bool(report.get("skipped", false)), "the oracle ran without being enabled")
	assert_eq(MatchClockConstraints.breaches().size(), 0, "a skipped audit logged a breach")
	MatchClockConstraints.enabled = true


func test_every_planted_breach_is_caught() -> void:
	for spec in TestPlants.all(PLANT_PATH):
		var plant: Dictionary = spec
		var name := str(plant.get("name", ""))
		var before := []
		for raw_id in TestPlants.expected(plant):
			before.append(str(raw_id))
		var report := MatchClockConstraints.replay([TestPlants.overrides(plant)])
		for raw_id in before:
			if TestPlants.miss(plant):
				assert_false(str(_ids(report)).contains(raw_id),
					"the control plant was mistaken for a catch of %s" % raw_id)
			else:
				assert_true(_ids(report).has(raw_id),
					"plant %s did not report %s (got %s)" % [name, raw_id, str(_ids(report))])


func test_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string(REGISTRY))
	var known: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for plant in TestPlants.all(PLANT_PATH):
		var name := str(plant.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		for raw_id in TestPlants.expected(plant):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not MatchClockConstraints.SCOPES.has(TestPlants.scope(plant)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_the_clock_window_holds_the_half_to_its_board() -> void:
	assert_false(MatchClockWindows.board_due(1, 2699.0, -1.0), "the board opened early")
	assert_true(MatchClockWindows.board_due(1, 2700.0, -1.0), "the board never opened")
	assert_false(MatchClockWindows.board_due(1, 2710.0, 2.0), "the board opened twice")
	assert_false(MatchClockWindows.board_due(3, 6300.0, -1.0), "a regulation board opened in extra time")


func test_the_clock_window_ends_a_half_on_time_plus_its_board() -> void:
	assert_false(MatchClockWindows.end_due(1, 2699.0, 45.0), "the first half ended early")
	assert_true(MatchClockWindows.end_due(1, 2745.0, 45.0), "the first half never ended")
	assert_false(MatchClockWindows.end_due(2, 5399.0, 0.0), "the second half ended early")
	assert_true(MatchClockWindows.end_due(2, 5400.0, -1.0), "a negative board still delayed the end")
	assert_false(MatchClockWindows.end_due(3, 9000.0, 0.0), "a regulation window closed extra time")
	assert_almost_eq(MatchClockWindows.regulation_end(2), 5400.0, 0.001)
	assert_almost_eq(MatchClockWindows.regulation_end(4), 0.0, 0.001)


func _added_base(scope: String) -> Dictionary:
	if scope == "board":
		return {"half": 1, "count": 3, "random": 10.0,
			"added": AddedTimeConstraints.board_of(1, 3, 10.0)}
	return {"cause": "goal", "restart": "", "credited": true}


func test_the_added_time_registry_reads_six_predicates() -> void:
	var counts := AddedTimeConstraints.registry_counts()
	assert_eq(int(counts["total"]), 6, "the registry should hold six predicates")
	assert_eq(int(counts["checked"]), 6, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(AddedTimeConstraints.checked_ids().size(), 6, "six predicates run at the oracle")


func test_a_clean_added_time_credit_is_green() -> void:
	var report := AddedTimeConstraints.audit("credit", _added_base("credit"))
	assert_true(bool(report.get("ok", false)),
		"a clean goal credit reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 6, "the audit did not run every predicate")


func test_a_clean_added_time_board_is_green() -> void:
	var report := AddedTimeConstraints.audit("board", _added_base("board"))
	assert_true(bool(report.get("ok", false)),
		"a clean board reported %s" % JSON.stringify(report.get("breaches")))


func test_an_unknown_added_time_scope_fails_closed() -> void:
	var report := AddedTimeConstraints.audit("moon", _added_base("credit"))
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_a_credited_restart_trips_the_catalog() -> void:
	var record := {"cause": "corner", "restart": "corner", "credited": true}
	assert_true(_ids(AddedTimeConstraints.audit("credit", record)).has("C-ADDED-01"),
		"a credited corner was not caught")


func test_an_uncredited_booked_foul_trips_its_predicate() -> void:
	var record := {"cause": "card", "restart": "penalty", "credited": false}
	assert_true(_ids(AddedTimeConstraints.audit("credit", record)).has("C-ADDED-02"),
		"an uncredited booked foul was not caught")


func test_an_uncredited_injury_trips_its_predicate() -> void:
	var record := {"cause": "injury", "restart": "", "credited": false}
	assert_true(_ids(AddedTimeConstraints.audit("credit", record)).has("C-ADDED-03"),
		"an uncredited injury was not caught")


func test_a_credited_kickoff_trips_the_goal_predicate() -> void:
	var record := {"cause": "kickoff", "restart": "", "credited": true}
	assert_true(_ids(AddedTimeConstraints.audit("credit", record)).has("C-ADDED-04"),
		"a credited kickoff was not caught")


func test_an_uncredited_substitution_trips_its_predicate() -> void:
	var record := {"cause": "substitution", "restart": "", "credited": false}
	assert_true(_ids(AddedTimeConstraints.audit("credit", record)).has("C-ADDED-05"),
		"an uncredited substitution was not caught")


func test_a_board_off_the_formula_trips_its_predicate() -> void:
	var record := {"half": 2, "count": 5, "random": 20.0, "added": 999.0}
	assert_true(_ids(AddedTimeConstraints.audit("board", record)).has("C-ADDED-06"),
		"a board off the formula was not caught")


func test_a_planted_added_time_counter_breach_trips_its_predicate() -> void:
	for name in ["routine_restart_credited", "booked_foul_uncredited", "injury_uncredited",
			"goal_uncredited", "substitution_uncredited", "board_off_formula"]:
		_probe_added_time(name)


func test_the_added_time_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in TestPlants.all(ADDED_PLANT_PATH):
		if TestPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_probe_added_time(str(controls[0]))


func test_the_added_time_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string(ADDED_REGISTRY))
	var known: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in TestPlants.all(ADDED_PLANT_PATH):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		for raw_id in TestPlants.expected(spec):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not AddedTimeConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_every_added_time_predicate_has_a_plant() -> void:
	var covered: Array = []
	for spec in TestPlants.all(ADDED_PLANT_PATH):
		if TestPlants.miss(spec):
			continue
		for raw_id in TestPlants.expected(spec):
			if not covered.has(str(raw_id)):
				covered.append(str(raw_id))
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string(ADDED_REGISTRY))
	var missing: Array = []
	for entry in registry.get("predicates", []):
		var raw_id := str((entry as Dictionary).get("id", ""))
		if not covered.has(raw_id):
			missing.append(raw_id)
	assert_true(missing.is_empty(), "tiered predicates with no plant: %s" % JSON.stringify(missing))


func _probe_added_time(name: String) -> void:
	var spec := TestPlants.plant(ADDED_PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	var scope := TestPlants.scope(spec, "credit")
	var clean := AddedTimeConstraints.audit(scope, _added_base(scope))
	for raw_id in TestPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "the clean state already reported %s" % raw_id)
	var state := _added_base(scope)
	for key in TestPlants.overrides(spec):
		state[key] = TestPlants.overrides(spec)[key]
	var after := AddedTimeConstraints.audit(scope, state)
	for raw_id in TestPlants.expected(spec):
		if TestPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])
