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


func _level_engine(seed: int) -> MatchEngine:
	var eng := MatchEngine.new(seed)
	eng.requires_winner = true
	eng.score = [0, 0]
	eng.teams[0]["score"] = 0
	eng.teams[1]["score"] = 0
	return eng

func _has_event(eng, kind: String) -> bool:
	for e in eng.events:
		if str(e.get("type", "")) == kind:
			return true
	return false

func _settle_shootout(eng) -> void:
	var guard := 0
	while eng.phase != "full_time" and guard < 60000:
		eng.tick()
		guard += 1


func test_a_level_tie_goes_to_extra_time() -> void:
	var eng := _level_engine(101)
	eng.half = 2
	eng.phase = "play"
	eng.clock = 5401.0
	eng.added[1] = 0.0
	eng.tick()
	assert_eq(eng.phase, "et_break", "a level tie needing a winner did not stop for extra time")
	assert_eq(eng.half, 2, "extra time started before the break")
	assert_true(_has_event(eng, "extra_time"), "the extra-time call was not narrated")

func test_a_decisive_match_ends_at_ninety() -> void:
	var eng := _level_engine(102)
	eng.half = 2
	eng.phase = "play"
	eng.score = [2, 1]
	eng.clock = 5401.0
	eng.added[1] = 0.0
	eng.tick()
	assert_eq(eng.phase, "full_time", "a decisive tie played extra time anyway")
	assert_eq(int(eng.winner), 0, "the winner was not the side ahead")
	assert_true(eng.shootout.is_empty(), "a decisive match went to penalties")

func test_a_level_tie_without_a_winner_rule_ends_at_ninety() -> void:
	var eng := MatchEngine.new(103)
	eng.half = 2
	eng.phase = "play"
	eng.clock = 5401.0
	eng.added[1] = 0.0
	eng.tick()
	assert_eq(eng.phase, "full_time", "a league draw was forced into extra time")
	assert_eq(int(eng.winner), -1, "a draw named a winner")

func test_extra_time_plays_both_periods_then_penalties() -> void:
	var eng := _level_engine(104)
	eng.half = 2
	eng.phase = "et_break"
	eng.clock = 5400.0
	eng.resume_after_break()
	assert_eq(eng.half, 3, "the first extra-time period did not start")
	assert_eq(eng.phase, "restart", "extra time did not kick off")
	assert_gt(float(eng.added[2]), 0.0, "the first extra-time period got no added time")
	eng.phase = "play"
	eng.clock = 6300.0 + float(eng.added[2]) + 0.1
	eng.tick()
	assert_eq(eng.phase, "et_break", "the first extra-time period did not end")
	assert_eq(eng.half, 3, "the half number moved during the extra-time break")
	eng.resume_after_break()
	assert_eq(eng.half, 4, "the second extra-time period did not start")
	assert_gt(float(eng.added[3]), 0.0, "the second extra-time period got no added time")
	eng.phase = "play"
	eng.clock = 7200.0 + float(eng.added[3]) + 0.1
	eng.tick()
	assert_eq(eng.phase, "shootout", "level after extra time did not go to penalties")
	assert_true(_has_event(eng, "shootout_start"), "the shootout was not announced")


func test_the_shootout_settles_the_tie() -> void:
	var eng := _level_engine(105)
	eng.phase = "shootout"
	eng._begin_shootout()
	_settle_shootout(eng)
	assert_eq(eng.phase, "full_time", "the shootout never finished")
	assert_true(_has_event(eng, "shootout_end"), "the shootout result was not narrated")
	assert_true(_has_event(eng, "full_time"), "the final whistle never came")
	assert_between(float(eng.winner), 0.0, 1.0, "the shootout named no winner")
	assert_gte(eng.shootout.size(), 5, "the shootout ended before five kicks were taken")
	assert_ne(int(eng.shootout_score[0]), int(eng.shootout_score[1]), "the shootout finished level")
	assert_eq(int(eng.score[0]), int(eng.score[1]), "penalties changed the match score")
	assert_true(eng.finished, "the match did not mark itself finished")

func test_the_shootout_is_deterministic_for_a_seed() -> void:
	var a := _level_engine(777)
	a._begin_shootout()
	_settle_shootout(a)
	var b := _level_engine(777)
	b._begin_shootout()
	_settle_shootout(b)
	assert_eq(a.shootout_score, b.shootout_score, "the same seed settled a different shootout")
	assert_eq(a.shootout.size(), b.shootout.size(), "the same seed took a different number of kicks")
	assert_eq(int(a.winner), int(b.winner), "the same seed named a different winner")

func test_the_shootout_stops_once_the_tie_is_decided() -> void:
	var eng := _level_engine(106)
	eng.shootout_score = [3, 0]
	eng.shootout = [
		{"team": 0}, {"team": 1}, {"team": 0}, {"team": 1}, {"team": 0}, {"team": 1},
	]
	assert_true(eng._shootout_decided(), "a three-goal lead with three kicks left was not decided")
	eng.shootout_score = [1, 1]
	assert_false(eng._shootout_decided(), "a level shootout was called early")

func test_extra_time_can_be_won_before_penalties() -> void:
	var eng := _level_engine(111)
	eng.half = 4
	eng.phase = "play"
	eng.added[3] = 1.0
	eng.score = [1, 0]
	eng.clock = 7201.0
	eng.tick()
	assert_eq(eng.phase, "full_time", "a tie won in extra time still went to penalties")
	assert_eq(int(eng.winner), 0, "the extra-time winner was not named")
	assert_true(eng.shootout.is_empty(), "a decided tie took penalties")

func test_the_break_only_starts_extra_time_when_it_is_due() -> void:
	var eng := _level_engine(112)
	eng.phase = "play"
	eng.resume_after_break()
	assert_eq(eng.half, 1, "a break resumed a match that was not in one")
	assert_eq(eng.phase, "play", "a break changed a live match")

func test_a_side_with_no_outfielders_still_fields_a_taker() -> void:
	var eng := _level_engine(113)
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			p.sent_off = true
	eng.shootout_ids = [[], []]
	var taker = eng._shootout_taker(0)
	assert_not_null(taker, "a side with no outfielders had no taker")
	assert_true(bool(taker.is_gk), "the fallback taker was not the keeper")

func test_the_decider_lines_read_well() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	assert_true(CommentaryExtraTime.extra_time(rng, "MUN", "MCI").contains("extra time"),
		"the extra-time line did not read")
	assert_true(CommentaryExtraTime.extra_time_start(rng, "MUN", "MCI") != "", "no extra-time kick-off line")
	assert_true(CommentaryExtraTime.extra_time_second(rng, "MUN", "MCI") != "", "no second-period line")
	assert_true(CommentaryExtraTime.extra_time_break() != "", "no extra-time break line")
	assert_true(CommentaryExtraTime.shootout_start(rng, "MUN").contains("MUN"), "no shootout start line")
	assert_true(CommentaryExtraTime.shootout_kick(rng, "Haaland", true).contains("Haaland"),
		"a scored kick did not name the taker")
	assert_true(CommentaryExtraTime.shootout_kick(rng, "Haaland", false).contains("Haaland"),
		"a missed kick did not name the taker")
	assert_true(CommentaryExtraTime.shootout_end("MUN", 4, 3).contains("4-3"), "no shootout result line")
	assert_true(CommentaryExtraTime.full_time_pens(rng, "MUN", 1, "MCI", 1, 4, 3).contains("MUN"),
		"the winning side was not named in the full-time line")
	assert_true(CommentaryExtraTime.full_time_pens(rng, "MUN", 1, "MCI", 1, 3, 4).contains("MCI"),
		"the winning side was not named in the full-time line")

func test_a_leftover_shootout_finishes_in_one_call() -> void:
	var eng := _level_engine(107)
	eng._begin_shootout()
	var frozen: float = eng.clock
	assert_true(eng.run_to_full_time(-1), "the leftover shootout did not reach full time")
	assert_eq(eng.clock, frozen, "the match clock ran during the shootout")
	assert_true(eng.winner >= 0, "the fast-forwarded shootout named no winner")


func test_the_extra_time_clock_reads_as_the_match_does() -> void:
	var eng := _level_engine(108)
	eng.half = 3
	eng.clock = 6000.0
	assert_eq(eng.display_clock(), "100:00", "the extra-time clock did not read in minutes")
	eng.clock = 6301.0
	assert_eq(eng.display_clock(), "105:00 +00:01", "extra-time added time did not read")
	eng.half = 4
	eng.clock = 7000.0
	assert_eq(eng.display_clock(), "116:40", "the second extra-time period did not read")
	eng.phase = "shootout"
	assert_eq(eng.display_clock(), "PENALTIES", "the clock did not hand over to the shootout")

func test_a_snapshot_keeps_the_decider() -> void:
	var eng := _level_engine(109)
	eng.phase = "shootout"
	eng._begin_shootout()
	eng.tick()
	eng.tick()
	var snap := eng.to_dict()
	var other := MatchEngine.new(1, "ENG-IPS1", "ENG-NEW1")
	other.from_dict(snap)
	assert_eq(other.phase, "shootout", "the snapshot lost the shootout phase")
	assert_true(other.requires_winner, "the snapshot lost the winner rule")
	assert_eq(other.shootout_score, eng.shootout_score, "the snapshot lost the shootout tally")
	assert_eq(other.shootout.size(), eng.shootout.size(), "the snapshot lost the kicks")
	assert_eq(other.shootout_ids, eng.shootout_ids, "the snapshot lost the kick order")

func test_the_full_time_card_names_the_shootout() -> void:
	var eng := _level_engine(110)
	eng.shootout_score = [4, 3]
	assert_eq(HudBannersBand.pens_line(eng), "PENS 4 – 3", "the card did not name the shootout")
	eng.shootout_score = [2, 2]
	assert_eq(HudBannersBand.pens_line(eng), "", "a level shootout was printed as a result")

func _rules_engine(seed_in: int, rules: Dictionary) -> MatchEngine:
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1", Callable(), rules)
	eng.requires_winner = true
	eng.score = [0, 0]
	eng.teams[0]["score"] = 0
	eng.teams[1]["score"] = 0
	return eng



func test_extra_time_grants_the_cup_bench() -> void:
	var fac := MatchBenchRules.for_fixture("FAC", "R1")
	assert_true(bool(fac["extra_time"]), "an FA Cup tie does not play extra time")
	var eng := _rules_engine(201, fac)
	assert_eq(int(eng.teams[0]["subs_left"]), 5, "the cup started with the wrong changes")
	eng._begin_extra_time()
	assert_eq(int(eng.teams[0]["subs_left"]), 6, "extra time did not grant a sixth change")
	assert_eq(int(eng.teams[0]["sub_limit"]), 6, "the manager card cap stayed at five")
	assert_eq(int(eng.teams[0]["window_limit"]), 4, "extra time did not grant a fourth stoppage")

func test_the_dfb_pokal_keeps_five_changes_but_earns_a_stoppage() -> void:
	var dfb := MatchBenchRules.for_fixture("DFBP", "R1")
	assert_false(bool(dfb["et_extra_sub"]), "the DFB-Pokal latest rule handed out a sixth change")
	var eng := _rules_engine(202, dfb)
	eng._begin_extra_time()
	assert_eq(int(eng.teams[0]["subs_left"]), 5, "the DFB-Pokal gained a sixth change")
	assert_eq(int(eng.teams[0]["window_limit"]), 4, "the DFB-Pokal gained no fourth stoppage")

func test_the_carabao_early_rounds_play_no_extra_time() -> void:
	assert_false(bool(MatchBenchRules.for_fixture("EFLC", "R1")["extra_time"]),
		"an early Carabao round was billed for extra time")
	assert_true(bool(MatchBenchRules.for_fixture("EFLC", "SF", 2)["extra_time"]),
		"the Carabao semi-final lost extra time")

func test_a_two_legged_tie_waits_for_the_second_leg() -> void:
	assert_false(bool(MatchBenchRules.for_fixture("UCL", "R16", 1)["extra_time"]),
		"the first leg of a UEFA tie claimed extra time")
	assert_true(bool(MatchBenchRules.for_fixture("UCL", "R16", 2)["extra_time"]),
		"the second leg of a UEFA tie lost extra time")

func test_a_uefa_league_phase_match_plays_no_extra_time() -> void:
	assert_false(bool(MatchBenchRules.for_fixture("UCL", "LP")["extra_time"]),
		"a UEFA league-phase draw was billed for extra time")

func test_both_extra_time_breaks_are_free_dugout_moments() -> void:
	var eng := _rules_engine(203, MatchBenchRules.for_fixture("FAC", "R1"))
	eng._begin_extra_time()
	eng.teams[0]["windows_used"] = int(eng.teams[0]["window_limit"])
	eng.phase = "et_break"
	var off = _outfield(eng, 0)
	assert_true(eng._bring_on(0, off, false, true, {"reason": "extra_time"}),
		"a change at the extra-time break was refused")
	assert_eq(int(eng.teams[0]["windows_used"]), 4, "the extra-time break spent a stoppage")

func test_the_manager_card_reads_the_match_allowance() -> void:
	var eng := _rules_engine(204, MatchBenchRules.for_fixture("FAC", "R1"))
	eng._begin_extra_time()
	var hud := HudManagers.new(Color.BLACK, Color.WHITE, Color.WHITE, Color.GRAY)
	hud.card = {"type": "substitution", "team": 0, "text": "A on for B", "window": 0}
	var lines := hud._lines(eng)
	assert_true(str(lines[1]).contains("0/6 changes"), "the card did not read the sixth change")
	assert_true(str(lines[1]).contains("window 0/4"), "the card did not read the fourth stoppage")

func test_the_break_cards_read_the_new_phases() -> void:
	assert_eq(HudBannersBand.break_title("et_break"), "EXTRA TIME", "the extra-time card had no title")
	assert_eq(HudBannersBand.break_title("shootout"), "PENALTIES", "the shootout card had no title")
	assert_eq(HudBannersBand.break_title("full_time"), "FULL TIME", "full time lost its title")
	assert_eq(HudBannersBand.break_hint("et_break", true, false, false),
		"EXTRA TIME STARTS SHORTLY", "the extra-time card had no hint")
	assert_eq(HudBannersBand.break_hint("shootout", false, false, false),
		"PENALTIES DECIDE IT", "the shootout card had no hint")


func test_extra_time_resets_the_stoppage_tally() -> void:
	var eng := _level_engine(205)
	eng.stoppage_events = 17
	eng.phase = "et_break"
	eng.half = 2
	eng.resume_after_break()
	assert_eq(int(eng.stoppage_events), 0, "extra time inherited the ninety's stoppage tally")
	assert_gt(float(eng.added[2]), 0.0, "the first extra period got no added time")
	eng.stoppage_events = 9
	eng.phase = "et_break"
	eng.half = 3
	eng.resume_after_break()
	assert_eq(int(eng.stoppage_events), 0, "the second extra period inherited the first's tally")
	assert_gt(float(eng.added[3]), 0.0, "the second extra period got no added time")

func test_a_straight_to_pens_round_takes_kicks_at_ninety() -> void:
	var eng := _level_engine(301)
	eng.extra_time_allowed = false
	eng.half = 2
	eng.phase = "play"
	eng.clock = 5401.0
	eng.added[1] = 0.0
	eng.tick()
	assert_eq(eng.phase, "shootout", "a pens-only round did not take kicks at ninety")
	assert_eq(eng.half, 2, "a pens-only round still played extra time")
	assert_false(_has_event(eng, "extra_time"), "a pens-only round called extra time")
	assert_true(_has_event(eng, "shootout_start"), "the shootout was not announced")


func test_a_round_that_allows_extra_time_still_breaks_for_it() -> void:
	var eng := _level_engine(302)
	eng.half = 2
	eng.phase = "play"
	eng.clock = 5401.0
	eng.added[1] = 0.0
	eng.tick()
	assert_eq(eng.phase, "et_break", "an extra-time round skipped the break")


func test_the_rounds_own_rule_names_the_decider() -> void:
	var carabao := MatchBenchRules.for_fixture("EFLC", "R1")
	assert_eq(str(carabao.get("decider", "")), "pens", "an early Carabao round did not go straight to kicks")
	assert_false(bool(carabao.get("extra_time", true)), "an early Carabao round billed extra time")
	var fac := MatchBenchRules.for_fixture("FAC", "R1")
	assert_eq(str(fac.get("decider", "")), "extra_time", "an FA Cup round lost its extra time")
	var league := MatchBenchRules.for_fixture("PL", "")
	assert_eq(str(league.get("decider", "")), "", "a league match asked for a decider")
	var lp := MatchBenchRules.for_fixture("UCL", "LP")
	assert_eq(str(lp.get("decider", "")), "", "a league-phase draw asked for a decider")


func test_a_two_legged_tie_plays_its_decider_only_when_level() -> void:
	var first_leg := MatchBenchRules.for_fixture("UCL", "R16", 1)
	assert_eq(str(first_leg.get("decider", "")), "", "the first leg claimed a decider")
	var level := MatchBenchRules.for_fixture("UCL", "R16", 2, true)
	assert_eq(str(level.get("decider", "")), "extra_time", "a level aggregate lost its decider")
	var ahead := MatchBenchRules.for_fixture("UCL", "R16", 2, false)
	assert_eq(str(ahead.get("decider", "")), "", "an unlevel aggregate still forced a decider")
	assert_false(bool(ahead.get("extra_time", true)), "an unlevel aggregate billed extra time")


func test_the_shootout_order_puts_the_keeper_last() -> void:
	var eng := _level_engine(303)
	eng._begin_shootout()
	for side in range(2):
		var ids: Array = eng.shootout_ids[side]
		assert_gte(ids.size(), 2, "a side named too few takers")
		var keeper = eng._gk_of(side)
		assert_eq(int(ids[ids.size() - 1]), int(keeper.id), "the keeper was not the last taker")
	assert_eq(int(eng.shootout_limit), MatchEngine.new(1).shootout_limit,
		"a full side did not get the five-kick round")


func test_a_short_side_takes_no_extra_kick() -> void:
	var eng := _level_engine(304)
	var left := 0
	for p in eng.players:
		if p.team == 0 and not p.is_gk and not p.sent_off:
			left += 1
			if left > 3:
				p.sent_off = true
	eng._begin_shootout()
	assert_eq(int(eng.shootout_limit), 4, "the short side was still billed five kicks")
	assert_false(LeagueShootout.decided([3, 3], [4, 4], 4), "a level short shootout was called")
	assert_true(LeagueShootout.decided([4, 3], [4, 4], 4), "a decided short shootout was not called")
	assert_true(LeagueShootout.decided([0, 3], [4, 4], 4), "a decided short shootout was not called")


func test_one_chance_law_for_both_paths() -> void:
	assert_eq(LeagueShootout.chance(50.0), 0.82, "the shared conversion law moved")
	assert_eq(LeagueShootout.chance(-200.0), 0.55, "the low floor moved")
	assert_eq(LeagueShootout.chance(0.0), 0.74, "the unboosted conversion moved")
	assert_eq(LeagueShootout.chance(200.0), 0.94, "the high ceiling moved")


func test_extra_time_goals_come_from_the_engine() -> void:
	var eng := _level_engine(305)
	eng.et_grant_done = true
	eng.regulation_score = [1, 0]
	eng.score = [2, 1]
	assert_true(eng.extra_time_played(), "the engine forgot it played extra time")
	assert_eq(eng.extra_time_goals(), [1, 1], "the extra-time goals were redrawn")
	var league := _level_engine(306)
	league.score = [1, 0]
	assert_false(league.extra_time_played(), "a league match claimed extra time")
	assert_eq(league.extra_time_goals(), [0, 0], "a league match invented extra-time goals")


func test_a_snapshot_keeps_the_rounds_decider() -> void:
	var eng := _level_engine(307)
	eng.extra_time_allowed = false
	eng.regulation_score = [0, 0]
	var snap := eng.to_dict()
	var other := MatchEngine.new(2, "ENG-MUN1", "ENG-MCI1")
	other.from_dict(snap)
	assert_false(other.extra_time_allowed, "the snapshot lost the pens-only rule")
	assert_eq(other.regulation_score, [0, 0], "the snapshot lost the ninety-minute score")


func test_an_unknown_tie_reads_as_level() -> void:
	assert_true(LeagueTieStore.aggregate_level("", "R16", 0), "a blank competition was not level")
	assert_true(LeagueTieStore.aggregate_level("UCL", "", 0), "a blank round was not level")
	assert_true(LeagueTieStore.aggregate_level("UCL", "R16", -1), "a missing tie index was not level")

func _eng(seed: int = 1) -> MatchEngine:
	var e := MatchEngine.new(seed)
	e.phase = "play"
	e.restart = {}
	return e

func _striker(e: MatchEngine):
	for p in e.players:
		if p.team == 0 and p.role == "ST":
			return p
	return null

func _clear_box(e: MatchEngine) -> void:
	for q in e.players:
		if q.team == 1 and not q.is_gk:
			q.pos = Vector2(e.L * 0.5, 4.0)
			q.vel = Vector2.ZERO

func _park_keeper(e: MatchEngine, at: Vector2) -> void:
	var gk = e._gk_of(1)
	gk.pos = at
	gk.cooldown = 0.0

func test_the_split_prices_every_shot_at_its_displayed_xg() -> void:
	var e := _eng(10)
	for xg in [0.006, 0.02, 0.05, 0.11, 0.3, 0.6, 0.86]:
		for save in [0.18, 0.5, 0.8, 0.95, 0.985]:
			var split: Array = e._shot_split(xg, save)
			var planned: float = float(split[0])
			var residual: float = float(split[1])
			var priced: float = planned + residual * (1.0 - save)
			assert_almost_eq(priced, xg, 0.0001,
				"chance %.3f against a %.2f save priced %.3f" % [xg, save, priced])
			assert_between(planned, 0.0, 1.0, "planned share left the unit interval")
			assert_between(residual, 0.0, 1.0, "residual share left the unit interval")
			assert_lte(planned + residual, 1.0, "the shot shares added up past one")

func test_the_split_keeps_unconverted_shots_on_target() -> void:
	var e := _eng(11)
	var split: Array = e._shot_split(0.12, 0.9)
	assert_between(float(split[1]), 0.2, 0.45,
		"a %.2f xG chance left %.2f of its shots as live on-target threats" % [0.12, split[1]])
	assert_between(float(split[0]) + float(split[1]), 0.25, 0.55,
		"the on-target share %.2f is outside the census family" % (float(split[0]) + float(split[1])))

func test_one_expected_goal_is_recorded_per_shot() -> void:
	var e := _eng(12)
	var p = _striker(e)
	var goal: Vector2 = e.target_goal_pos(0)
	p.pos = goal + Vector2(-10.0, 0.0)
	_clear_box(e)
	_park_keeper(e, goal + Vector2(-0.6, 0.0))
	var xg_sum := 0.0
	var on_target := 0
	var n := 200
	for i in range(n):
		e.rng.seed = 5000 + i
		var before: float = float(e.stats[0]["xg"])
		var shots: int = int(e.stats[0]["shots"])
		xg_sum += e.expected_goals(p.pos, 0.0, 0, p)
		e.shoot_ball(p, 0.0, 0.5, 1.0)
		assert_eq(int(e.stats[0]["shots"]), shots + 1, "the shot was counted twice")
		var added: float = float(e.stats[0]["xg"]) - before
		assert_almost_eq(added, e.expected_goals(p.pos, 0.0, 0, p), 0.0001,
			"the shot recorded %.3f xG against a %.3f chance" % [added, e.expected_goals(p.pos, 0.0, 0, p)])
		if int(e.stats[0]["on_target"]) > on_target:
			on_target += 1
	assert_between(float(on_target) / float(n), 0.15, 0.60,
		"%.0f%% of a 10 m chance was on target" % (100.0 * float(on_target) / float(n)))
	assert_gt(xg_sum / float(n), 0.03, "fixture is not a real chance")

func test_a_priced_miss_never_converts_at_the_goal_line() -> void:
	var e := _eng(7)
	var p = _striker(e)
	var goal: Vector2 = e.target_goal_pos(0)
	p.pos = goal + Vector2(-14.0, 0.0)
	_clear_box(e)
	_park_keeper(e, goal + Vector2(-0.6, 0.0))
	var ball = e.ball
	ball.pos = goal + Vector2(-0.4, goal.y)
	ball.vel = Vector2(40.0, 0.0)
	ball.z = 1.0
	ball.vz = 0.0
	ball.owner_id = -1
	ball.shot_team = 0
	ball.shot_time = e.clock
	ball.shot_saved = false
	ball.shot_save_p = 0.5
	ball.shot_branch = "miss"
	ball.planned_goal = false
	ball.last_touch_id = p.id
	ball.last_touch_team = 0
	for i in range(30):
		e.tick()
	assert_eq(int(e.score[0]), 0, "a miss-branch ball converted at the goal line")
	assert_eq(int(e.score[1]), 0, "the miss-branch goal was credited to the wrong side")


func test_force_goal_shots_are_planned_branches() -> void:
	var e := _eng(9)
	var p = _striker(e)
	var goal: Vector2 = e.target_goal_pos(0)
	p.pos = goal + Vector2(-10.0, 0.0)
	_clear_box(e)
	_park_keeper(e, goal + Vector2(-0.6, 0.0))
	e.shoot_ball(p, 0.0, 0.5, 1.0, "shot", true)
	assert_true(e.ball.planned_goal, "a forced shot did not plan the goal")
	assert_eq(str(e.ball.shot_branch), "planned", "the forced shot lost its branch")


func test_a_header_carries_its_priced_branch() -> void:
	var e := _eng(11)
	var p = _striker(e)
	var goal: Vector2 = e.target_goal_pos(0)
	p.pos = goal + Vector2(-12.0, 2.0)
	_clear_box(e)
	_park_keeper(e, goal + Vector2(-0.6, 0.0))
	e.possession_team = 0
	e.ball.last_touch_team = 0
	e._header(p)
	assert_true(str(e.ball.shot_branch) in ["planned", "save", "miss"],
		"the header left no priced branch on the ball")
	assert_eq(int(e.ball.shot_team), -1, "a header is not a shot-team ball")
	assert_eq(float(e.ball.shot_save_p) < 0.0, false, "the header carried no priced save")


func test_block_share_prices_a_crowded_lane() -> void:
	var e := _eng(13)
	var goal: Vector2 = e.target_goal_pos(0)
	_clear_box(e)
	_park_keeper(e, goal + Vector2(-0.6, 0.0))
	var spot: Vector2 = goal + Vector2(-10.0, 0.0)
	var open_lane: float = e.shot_block_share(spot, goal, 0)
	assert_lt(open_lane, 0.10, "an empty lane priced as crowded")
	var open_xg: float = e.expected_goals(spot, 0.0, 0)
	var defender = null
	for q in e.players:
		if q.team == 1 and not q.is_gk:
			defender = q
			break
	defender.pos = goal + Vector2(-5.0, 0.0)
	defender.cooldown = 0.0
	var crowded: float = e.shot_block_share(spot, goal, 0)
	assert_gt(crowded, 0.40, "a body on the lane priced as open")
	var crowded_xg: float = e.expected_goals(spot, 0.0, 0)
	assert_lt(crowded_xg, open_xg * 0.80,
		"a crowded lane did not price below the open lane")


func test_low_quality_chance_converts_rarely() -> void:
	var e := _eng(13)
	var p = _striker(e)
	var goal: Vector2 = e.target_goal_pos(0)
	p.pos = goal + Vector2(-30.0, 14.0)
	_clear_box(e)
	var planned := 0
	var n := 300
	var xg_sum := 0.0
	for i in range(n):
		e.rng.seed = 9000 + i
		xg_sum += e.expected_goals(p.pos, 0.0, 0)
		e.shoot_ball(p, 0.0, 0.5, 1.0)
		if e.ball.planned_goal:
			planned += 1
	assert_lt(float(planned) / float(n), 0.10, "a 33m shot converted far too often")
	assert_gt(xg_sum / float(n), 0.0, "xG was not recorded for a long shot")

func test_converted_shot_beats_the_line_save() -> void:
	var e := _eng(14)
	e.teams[0]["dir"] = 1
	e.teams[1]["dir"] = -1
	_park_keeper(e, Vector2(e.L - 1.0, 34.0))
	e.ball.owner_id = -1
	e.ball.planned_goal = true
	e.ball.shot_team = 0
	e.ball.pos = Vector2(e.L - 0.2, 34.0)
	e.ball.vel = Vector2(40.0, 0.0)
	e.ball.z = 0.4
	e.ball.vz = 0.0
	e.tick()
	assert_eq(int(e.score[0]), 1, "a converted shot was still saved on the line")

func test_an_unconverted_shot_can_still_beat_the_keeper() -> void:
	var e := _eng(20)
	e.teams[0]["dir"] = 1
	e.teams[1]["dir"] = -1
	_park_keeper(e, Vector2(e.L - 1.0, 24.0))
	var goals := 0
	for i in range(40):
		e.score[0] = 0
		e.phase = "play"
		e.ball.owner_id = -1
		e.ball.planned_goal = false
		e.ball.shot_team = 0
		e.ball.shot_time = e.clock
		e.ball.pos = Vector2(e.L, 37.0)
		e.ball.vel = Vector2(40.0, 0.0)
		e.ball.z = 0.4
		e.ball.vz = 0.0
		e.rng.seed = 1700 + i
		e._check_rules()
		if int(e.score[0]) > 0:
			goals += 1
	assert_eq(goals, 40, "an on-target shot beat by an out-of-position keeper was still saved")

func test_a_keeper_in_position_saves_a_live_on_target_shot() -> void:
	var e := _eng(21)
	e.teams[0]["dir"] = 1
	e.teams[1]["dir"] = -1
	_park_keeper(e, Vector2(e.L - 1.0, 37.0))
	var goals := 0
	var saves := 0
	for i in range(40):
		e.score[0] = 0
		e.phase = "play"
		e.ball.owner_id = -1
		e.ball.planned_goal = false
		e.ball.shot_team = 0
		e.ball.shot_time = e.clock
		e.ball.pos = Vector2(e.L, 37.0)
		e.ball.vel = Vector2(40.0, 0.0)
		e.ball.z = 0.4
		e.ball.vz = 0.0
		e.rng.seed = 1900 + i
		e._check_rules()
		if int(e.score[0]) > 0:
			goals += 1
		if e.phase == "play":
			saves += 1
	assert_gt(saves, 30, "a keeper on the shot line let too many live shots through")
	assert_lt(goals, 10, "the goal line ignored a keeper standing on the shot")

func test_unconverted_shots_are_not_all_steered_at_the_keeper() -> void:
	var e := _eng(15)
	var p = _striker(e)
	var goal: Vector2 = e.target_goal_pos(0)
	p.pos = goal + Vector2(-12.0, 4.0)
	_clear_box(e)
	_park_keeper(e, goal + Vector2(-0.6, 0.0))
	var spread := 0.0
	var live := 0
	var n := 300
	for i in range(n):
		e.rng.seed = 3000 + i
		e.shoot_ball(p, 2.4, 0.6, 1.0)
		if e.ball.planned_goal:
			continue
		live += 1
		var dir: Vector2 = e.ball.vel.normalized()
		spread += absf((goal.x - p.pos.x) * dir.y / maxf(absf(dir.x), 0.01))
	assert_gt(live, n / 2, "almost every shot was a planned goal")
	assert_gt(spread / float(maxi(live, 1)), 1.5,
		"unconverted shots were steered back at the keeper")

func test_a_new_touch_clears_the_planned_flag() -> void:
	var e := _eng(16)
	var p = _striker(e)
	e.ball.planned_goal = true
	e._claim_ball(p)
	assert_false(e.ball.planned_goal, "a claimed ball kept the planned-goal flag")
	e.ball.planned_goal = true
	e.pass_ball(p, p.pos + Vector2(8.0, 0.0))
	assert_false(e.ball.planned_goal, "a pass kept the planned-goal flag")

func test_a_penalty_counts_one_shot_and_one_xg() -> void:
	var e := _eng(17)
	var p = _striker(e)
	var goal: Vector2 = e.target_goal_pos(0)
	p.pos = goal + Vector2(-11.0, 0.0)
	e._start_restart("penalty", 0, p.pos)
	var shots: int = int(e.stats[0]["shots"])
	var xg: float = float(e.stats[0]["xg"])
	var on_target: int = int(e.stats[0]["on_target"])
	e._execute_restart()
	assert_eq(int(e.stats[0]["shots"]), shots + 1, "the penalty was counted as two shots")
	assert_gte(int(e.stats[0]["on_target"]), on_target, "the penalty never counted as on target")
	var taker = e.by_id.get(e.ball.last_touch_id, null)
	assert_true(taker != null, "the penalty left no taker on the ball")
	var added: float = float(e.stats[0]["xg"]) - xg
	assert_almost_eq(added, e.penalty_conversion(taker), 0.0001,
		"the penalty carried %.3f xG against a %.3f conversion" % [added, e.penalty_conversion(taker)])

func test_a_penalty_nearly_always_scores() -> void:
	var e := _eng(18)
	var p = _striker(e)
	var goal: Vector2 = e.target_goal_pos(0)
	p.pos = goal + Vector2(-11.0, 0.0)
	var scored := 0
	var n := 200
	for i in range(n):
		e.rng.seed = 6100 + i
		var split: Array = e._shot_split(e.penalty_conversion(p), 0.9)
		if e.rng.randf() < float(split[0]) + float(split[1]) * 0.1:
			scored += 1
	assert_gt(float(scored) / float(n), 0.6, "a penalty scored less than six times in ten")

func test_shot_records_expected_goals() -> void:
	var e := _eng(19)
	var p = _striker(e)
	var goal: Vector2 = e.target_goal_pos(0)
	p.pos = goal + Vector2(-10.0, 0.0)
	_clear_box(e)
	e.shoot_ball(p, 0.0, 0.5, 1.0)
	assert_eq(int(e.stats[0]["shots"]), 1, "the shot was not counted")
	assert_gt(float(e.stats[0]["xg"]), 0.0, "no xG was accumulated")
	assert_lte(int(e.stats[0]["on_target"]), 1, "one shot was counted on target twice")


func test_chance_quality_tracks_the_defence_faced() -> void:


	var weak := MatchEngine.new(1, "ENG-MCI1", "ENG-IPS1")
	var strong := MatchEngine.new(1, "ENG-MCI1", "ENG-NEW1")
	var spot: Vector2 = weak.target_goal_pos(0) + Vector2(-14.0, 5.0)
	var vs_weak: float = weak.expected_goals(spot, 0.0, 0) / _open_home("ENG-MCI1", "ENG-IPS1")
	var vs_strong: float = strong.expected_goals(spot, 0.0, 0) / _open_home("ENG-MCI1", "ENG-NEW1")
	assert_gt(vs_weak, vs_strong, "a shot against a weak defence was not worth more")
	var ex_weak := PoissonModel.defence_exponents("ENG-MCI1", "ENG-IPS1")
	var ex_strong := PoissonModel.defence_exponents("ENG-MCI1", "ENG-NEW1")
	var expected: float = exp(MatchEngine.XG_CONTEST_ELASTICITY * (ex_weak.x - ex_strong.x))
	assert_almost_eq(vs_weak / vs_strong, expected, 0.001,
		"the contest gap does not read the model's defensive exponent")


func _open_total(home: String, away: String) -> float:
	var ex := PoissonModel.side_exponents(home, away)
	return (PoissonModel.HOME_XG * exp(ex.x) + PoissonModel.AWAY_XG * exp(ex.y)) / (PoissonModel.HOME_XG + PoissonModel.AWAY_XG)


func _open_home(home: String, away: String) -> float:
	var ex := PoissonModel.side_exponents(home, away)
	var total := _open_total(home, away)
	return minf(total, sqrt(total * exp(ex.x)))


func _open_away(home: String, away: String) -> float:
	var ex := PoissonModel.side_exponents(home, away)
	var total := _open_total(home, away)
	return minf(total, sqrt(total * exp(ex.y)))

func test_chance_quality_tracks_how_open_the_fixture_is() -> void:


	var even := MatchEngine.new(1, "ENG-MCI1", "ENG-MCI1")
	var gap := MatchEngine.new(1, "ENG-MCI1", "ENG-IPS1")
	var spot: Vector2 = even.target_goal_pos(0) + Vector2(-14.0, 5.0)
	var in_even: float = even.expected_goals(spot, 0.0, 0)
	var in_gap: float = gap.expected_goals(spot, 0.0, 0)
	assert_gt(in_gap, in_even, "the open fixture did not price the same chance higher")
	var eg := PoissonModel.exponent_terms("ENG-MCI1", "ENG-IPS1")
	var ee := PoissonModel.exponent_terms("ENG-MCI1", "ENG-MCI1")
	var contest: float = exp(MatchEngine.XG_CONTEST_ELASTICITY * ((eg["attack"].x + eg["defence"].x) - (ee["attack"].x + ee["defence"].x)))
	var expected: float = contest * _open_home("ENG-MCI1", "ENG-IPS1") / _open_home("ENG-MCI1", "ENG-MCI1")
	assert_almost_eq(in_gap / in_even, expected, 0.001,
		"the level gap between the anchors is not the model's openness")

func test_contest_factor_is_bounded_and_reads_the_ratings() -> void:


	var strong_home := MatchEngine.new(1, "ENG-MCI1", "ENG-IPS1")
	var even := MatchEngine.new(1, "ENG-MCI1", "ENG-MCI1")
	var strong_away := MatchEngine.new(1, "ENG-IPS1", "ENG-MCI1")
	var gap_home: float = float(strong_home.xg_form[0]) / _open_home("ENG-MCI1", "ENG-IPS1")
	var evening: float = float(even.xg_form[0]) / _open_home("ENG-MCI1", "ENG-MCI1")
	var gap_away: float = float(strong_away.xg_form[0]) / _open_home("ENG-IPS1", "ENG-MCI1")
	assert_gt(gap_home, evening, "a top side against a weak defence did not get the better contest")
	assert_lt(gap_away, evening, "a weak side at home was given the same contest as an even fixture")
	for pair in [["ENG-MCI1", "ENG-IPS1"], ["ENG-MCI1", "ENG-MCI1"], ["ENG-MCI1", "ENG-ARS1"], ["ENG-IPS1", "ENG-MCI1"], ["ENG-IPS1", "ENG-ARS1"]]:
		var e := MatchEngine.new(1, pair[0], pair[1])
		assert_between(float(e.xg_form[0]), 0.30, 3.00,
			"%s v %s home contest factor is out of family" % [pair[0], pair[1]])
		assert_between(float(e.xg_form[1]), 0.30, 3.00,
			"%s v %s away contest factor is out of family" % [pair[0], pair[1]])

func test_equal_squads_carry_no_pricing_edge() -> void:


	var e := MatchEngine.new(1, "ENG-MCI1", "ENG-MCI1")
	assert_eq(MatchEngine.XG_HOME_EDGE, 0.0, "the finishing multiplier prices the venue again")
	assert_almost_eq(float(e.xg_form[0]) / float(e.xg_form[1]), 1.0, 0.0001,
		"equal squads did not read the same chance quality")
	var goal: Vector2 = e.target_goal_pos(0)
	var xg: float = e.expected_goals(goal + Vector2(-11.0, 0.0), 0.0, 0)
	assert_between(xg, 0.039, 0.048, "a central 11 m chance is outside the calibrated band")

func test_the_canonical_chance_sits_on_the_census_level() -> void:


	var even := MatchEngine.new(1, "ENG-MCI1", "ENG-MCI1")
	var strong := MatchEngine.new(1, "ENG-MCI1", "ENG-IPS1")
	var even_xg: float = even.expected_goals(even.target_goal_pos(0) + Vector2(-12.0, 0.0), 0.0, 0)
	var strong_xg: float = strong.expected_goals(strong.target_goal_pos(0) + Vector2(-12.0, 0.0), 0.0, 0)
	assert_between(even_xg, 0.033, 0.041, "the even fixture's chance left the calibrated level")
	assert_between(strong_xg, 0.055, 0.066, "the rating-gap chance left the calibrated level")

func test_underdog_openness_is_capped_below_the_fixture_total() -> void:


	var gap := MatchEngine.new(1, "ENG-MCI1", "ENG-IPS1")
	var total := _open_total("ENG-MCI1", "ENG-IPS1")
	assert_almost_eq(float(gap.xg_form[0]) / exp(MatchEngine.XG_CONTEST_ELASTICITY * (
		PoissonModel.exponent_terms("ENG-MCI1", "ENG-IPS1")["attack"].x
		+ PoissonModel.exponent_terms("ENG-MCI1", "ENG-IPS1")["defence"].x)), total, 0.001,
		"the favourite still reads the fixture's shared openness")
	assert_lt(_open_away("ENG-MCI1", "ENG-IPS1"), total,
		"the underdog kept the shared openness that overprices thin chances")
	assert_almost_eq(float(gap.xg_form[1]), exp(MatchEngine.XG_CONTEST_ELASTICITY * (
		PoissonModel.exponent_terms("ENG-MCI1", "ENG-IPS1")["attack"].y
		+ PoissonModel.exponent_terms("ENG-MCI1", "ENG-IPS1")["defence"].y)) * _open_away("ENG-MCI1", "ENG-IPS1"), 0.001,
		"the underdog's chance quality is not the capped openness")