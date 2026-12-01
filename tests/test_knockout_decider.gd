extends GdToolsTest


func _level_engine(seed_value: int) -> MatchEngine:
	var eng := MatchEngine.new(seed_value)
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
	assert_true(LeagueCupTie.aggregate_level("", "R16", 0), "a blank competition was not level")
	assert_true(LeagueCupTie.aggregate_level("UCL", "", 0), "a blank round was not level")
	assert_true(LeagueCupTie.aggregate_level("UCL", "R16", -1), "a missing tie index was not level")