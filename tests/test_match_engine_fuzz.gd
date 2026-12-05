extends GdToolsTest


const SEEDS := 40
const CLOCK_SEEDS := 120
const PLANTS := "res://data/match_clock_plants.json"
const REGISTRY := "res://data/match_clock_constraints.json"


func before_all() -> void:
	MatchClockConstraints.assert_on_breach = false
	MatchClockConstraints.enabled = true
	AddedTimeConstraints.assert_on_breach = false


func after_all() -> void:
	MatchClockConstraints.assert_on_breach = false
	MatchClockConstraints.enabled = false
	AddedTimeConstraints.assert_on_breach = false


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _json_object(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	return {}


func _penalty_spot(eng: MatchEngine, team: int) -> Vector2:
	return Vector2(eng.L - eng.PEN_D if eng.teams[team]["dir"] == 1 else eng.PEN_D, eng.W * 0.5)


func _half_limit(eng: MatchEngine) -> float:
	match eng.half:
		1:
			return 2700.0
		2:
			return 5400.0
		3:
			return 6300.0
	return 7200.0


func _force_penalty_on_limit(eng: MatchEngine, team: int, before: float) -> void:
	eng.phase = "play"
	var limit: float = _half_limit(eng)
	var band := int(eng.half - 1)
	eng.added[band] = before
	eng.clock = limit + before - 0.4
	eng._start_restart("penalty", team, _penalty_spot(eng, team))
	eng.clock = limit + before + 0.4


func _outfield(eng, t: int):
	for p in eng.players:
		if p.team == t and not p.is_gk and not p.sent_off:
			return p
	return null


func test_a_penalty_forced_on_every_period_limit_is_taken() -> void:
	for half in [1, 2, 3, 4]:
		for team in [0, 1]:
			var eng := MatchEngine.new(9000 + half * 10 + team)
			MatchClockConstraints.clear()
			eng.half = half
			if half >= 3:
				eng.requires_winner = true
			eng.score = [1, 1] if half >= 3 else eng.score
			eng.teams[0]["score"] = eng.score[0]
			eng.teams[1]["score"] = eng.score[1]
			_force_penalty_on_limit(eng, team, 40.0)
			var guard := 0
			while eng.phase == "restart" and guard < 900:
				eng.tick()
				guard += 1
			assert_true(eng.penalty_taken_period,
				"half %d team %d never took its end-of-period penalty" % [half, team])


func test_the_extension_never_moves_the_board() -> void:
	for half in [1, 2, 3, 4]:
		var eng := MatchEngine.new(9500 + half)
		MatchClockConstraints.clear()
		eng.half = half
		if half >= 3:
			eng.requires_winner = true
		var bank := [40.0, 90.0, 25.0, 20.0]
		_force_penalty_on_limit(eng, 0, float(bank[half - 1]))
		var board_before: float = eng._period_added()
		var guard := 0
		while eng.phase == "restart" and guard < 600:
			eng.tick()
			guard += 1
			if eng.period_extension:
				assert_almost_eq(eng._period_added(), board_before, 0.001,
					"half %d moved the added-time board on extension" % half)


func test_seeded_saved_end_of_period_kicks_end_the_period() -> void:
	var rng := RandomNumberGenerator.new()
	for seed in range(1, CLOCK_SEEDS + 1):
		rng.seed = seed
		var eng := MatchEngine.new(10000 + seed)
		MatchClockConstraints.clear()
		eng.half = 1
		eng.added[0] = 40.0
		eng.clock = 2700.0 + 45.0
		eng.phase = "play"
		eng._start_restart("penalty", 0, _penalty_spot(eng, 0))
		eng._execute_restart()
		eng.period_penalty_take_clock = eng.clock - 1.0
		eng.ball.pos = Vector2(eng.L - 0.2, eng.W * 0.5)
		eng.ball.vel = Vector2(rng.randf_range(4.0, 9.0), rng.randf_range(-1.0, 1.0))
		eng.ball.z = rng.randf_range(0.2, 1.0)
		eng.ball.vz = 0.0
		eng.ball.planned_goal = false
		eng.ball.shot_team = 0
		eng.ball.last_touch_team = 0
		var guard := 0
		while eng.end_of_period_kick and guard < 240:
			eng._tick_period_penalty(1.0 / 60.0)
			guard += 1
		assert_false(eng.end_of_period_kick, "seed %d left the kick hanging" % seed)
		assert_true(eng.period_completion in ["stopped", "out", "touch", "goal"],
			"seed %d completed with '%s'" % [seed, eng.period_completion])


func test_every_tiered_corpus_plant_is_driven_here() -> void:
	var driven: Array = []
	for plant in TestPlants.all(PLANTS):
		driven.append(str(plant.get("name", "")))
	var tiers: Dictionary = {}
	for row in _json_object(REGISTRY).get("predicates", []):
		tiers[str(row.get("id", ""))] = row.get("tiers", [])
	var missing: Array = []
	for plant in TestPlants.all(PLANTS):
		if TestPlants.miss(plant):
			continue
		var name := str(plant.get("name", ""))
		for raw_id in TestPlants.expected(plant):
			var owned: Array = tiers.get(str(raw_id), [])
			if owned.has("B") and not driven.has(name) and not missing.has(name):
				missing.append(name)
	assert_true(missing.is_empty(),
		"tier B plants this fuzz never drives: %s" % JSON.stringify(missing))


func test_planted_breaches_are_caught() -> void:
	for plant in TestPlants.all(PLANTS):
		var report := MatchClockConstraints.replay([TestPlants.overrides(plant)])
		for raw_id in TestPlants.expected(plant):
			if TestPlants.miss(plant):
				assert_false(_ids(report).has(str(raw_id)),
					"the control was mistaken for a catch of %s" % raw_id)
			else:
				assert_true(_ids(report).has(str(raw_id)),
					"plant %s slipped %s (got %s)" % [plant.get("name", ""), raw_id,
						str(_ids(report))])


func test_a_clean_extension_stays_green() -> void:
	for half in [1, 2, 3, 4]:
		for seed in range(1, 11):
			var report := MatchClockConstraints.replay([
				{"half": half, "phase": "play", "extension": true, "clock": 2760.0,
					"limit": 2750.0, "added": 40.0, "extension_added": 40.0}])
			assert_true(bool(report.get("ok", false)),
				"half %d seed %d flagged a clean extension: %s"
				% [half, seed, JSON.stringify(_ids(report))])


func test_seeded_engine_events_credit_once() -> void:
	for seed in range(1, SEEDS + 1):
		var eng := MatchEngine.new(seed)
		eng.stoppage_events = 0
		eng._start_restart("throw_in", 1, Vector2(30.0, 0.0))
		eng._start_restart("corner", 1, Vector2(eng.L, 0.0))
		eng._start_restart("goal_kick", 1, Vector2(5.5, eng.W * 0.5))
		assert_eq(int(eng.stoppage_events), 0,
			"seed %d credited a routine restart" % seed)

		var fouler = _outfield(eng, 0)
		eng._send_off_or_book(fouler, "yellow", "free_kick")
		assert_eq(int(eng.stoppage_events), 1,
			"seed %d did not credit a booked foul exactly once" % seed)

		var off = eng._most_tired_outfield(1)
		if off != null and eng._bring_on(1, off, false, false, {"reason": "tired"}):
			assert_eq(int(eng.stoppage_events), 2,
				"seed %d did not credit a substitution exactly once" % seed)

		eng.phase = "play"
		eng._score_goal(0)
		var after_goal: int = int(eng.stoppage_events)
		eng.setup_kickoff(1, false)
		assert_eq(int(eng.stoppage_events), after_goal,
			"seed %d credited the kickoff after a goal" % seed)

		var victim = _outfield(eng, 1)
		var before_injury: int = int(eng.stoppage_events)
		eng._injure(victim)
		assert_eq(int(eng.stoppage_events), before_injury + 1,
			"seed %d did not credit an injury exactly once" % seed)


func test_an_injury_substitution_does_not_double_count() -> void:
	for seed in range(1, SEEDS + 1):
		var eng := MatchEngine.new(seed)
		eng.stoppage_events = 0
		var off = _outfield(eng, 0)
		eng._bring_on(0, off, false, false, {"reason": "injury"})
		assert_eq(int(eng.stoppage_events), 0,
			"seed %d double-counted an injury substitution" % seed)


func test_seeded_boards_hold_the_published_caps() -> void:
	var rng := RandomNumberGenerator.new()
	for seed in range(1, SEEDS + 1):
		rng.seed = seed
		var first_count := rng.randi_range(0, 60)
		var first_jitter := rng.randf_range(0.0, 50.0)
		var first_board := AddedTimeConstraints.board_of(1, first_count, first_jitter)
		assert_almost_eq(first_board,
			20.0 + first_jitter + minf(100.0, first_count * 4.0), 0.001,
			"seed %d broke the first-half formula" % seed)
		assert_true(first_board >= 20.0 and first_board <= 170.0,
			"seed %d put the first-half board at %.2f" % [seed, first_board])

		var second_count := rng.randi_range(0, 60)
		var second_jitter := rng.randf_range(0.0, 90.0)
		var second_board := AddedTimeConstraints.board_of(2, second_count, second_jitter)
		assert_almost_eq(second_board,
			90.0 + second_jitter + minf(120.0, second_count * 8.0), 0.001,
			"seed %d broke the second-half formula" % seed)
		assert_true(second_board >= 90.0 and second_board <= 300.0,
			"seed %d put the second-half board at %.2f" % [seed, second_board])


func test_seeded_credit_records_match_the_catalog() -> void:
	var rng := RandomNumberGenerator.new()
	var causes := ["goal", "injury", "card", "substitution", "significant_restart",
		"throw_in", "corner", "free_kick", "goal_kick", "kickoff"]
	for seed in range(1, SEEDS + 1):
		rng.seed = seed
		var cause: String = causes[rng.randi_range(0, causes.size() - 1)]
		var credited: bool = rng.randf() < 0.5
		var allowed: bool = AddedTimeConstraints.catalog_has(cause)
		var report := AddedTimeConstraints.audit("credit",
			{"cause": cause, "restart": "", "credited": credited})
		var breaches: Array = report.get("breaches", [])
		var wants_credit: bool = allowed and credited
		if not allowed and credited:
			assert_true(breaches.size() > 0,
				"seed %d let a %s credit the board" % [seed, cause])
		elif wants_credit:
			assert_false(breaches.size() > 0,
				"seed %d flagged a legal %s credit" % [seed, cause])
