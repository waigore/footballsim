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


func test_the_registry_reads_thirteen_predicates() -> void:
	var counts := MatchPhaseConstraints.registry_counts()
	assert_eq(int(counts["total"]), 13, "the registry should hold thirteen predicates")
	assert_eq(int(counts["checked"]), 13, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(MatchPhaseConstraints.checked_ids().size(), 13, "thirteen predicates run at the oracle")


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
	var eng := MatchEngine.new(7113)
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

