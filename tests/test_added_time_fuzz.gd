extends GdToolsTest


const SEEDS := 40


func before_all() -> void:
	AddedTimeConstraints.assert_on_breach = false


func after_all() -> void:
	AddedTimeConstraints.assert_on_breach = false


func _outfield(eng, t: int):
	for p in eng.players:
		if p.team == t and not p.is_gk and not p.sent_off:
			return p
	return null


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
