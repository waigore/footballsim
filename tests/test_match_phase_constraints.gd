extends GdToolsTest


func before_all() -> void:
	MatchPhaseConstraints.assert_on_breach = false
	MatchPhaseConstraints.enabled = true
	MatchPhaseConstraints.clear()


func after_all() -> void:
	MatchPhaseConstraints.enabled = false
	MatchPhaseConstraints.assert_on_breach = false
	MatchPhaseConstraints.clear()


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


func test_the_registry_reads_eleven_predicates() -> void:
	var counts := MatchPhaseConstraints.registry_counts()
	assert_eq(int(counts["total"]), 11, "the registry should hold eleven predicates")
	assert_eq(int(counts["checked"]), 11, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(MatchPhaseConstraints.checked_ids().size(), 11, "eleven predicates run at the oracle")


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


func test_the_oracle_stays_off_unless_enabled() -> void:
	MatchPhaseConstraints.enabled = false
	MatchPhaseConstraints.clear()
	var eng := MatchEngine.new(17)
	eng.score = [3, 0]
	var report := MatchPhaseConstraints.audit("tick", eng)
	assert_true(bool(report.get("skipped", false)), "the oracle ran without being enabled")
	assert_eq(MatchPhaseConstraints.breaches().size(), 0, "a skipped audit logged a breach")
	MatchPhaseConstraints.enabled = true
