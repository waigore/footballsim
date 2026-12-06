extends GdToolsTest


func before_all() -> void:
	MatchPhaseConstraints.assert_on_breach = false
	MatchPhaseConstraints.enabled = true
	MatchPhaseConstraints.clear()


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


func test_the_registry_reads_twenty_one_predicates() -> void:
	var counts := MatchPhaseConstraints.registry_counts()
	assert_eq(int(counts["total"]), 21, "the registry should hold twenty-one predicates")
	assert_eq(int(counts["checked"]), 21, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(MatchPhaseConstraints.checked_ids().size(), 21, "twenty-one predicates run at the oracle")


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
			assert_gte(q.pos.distance_to(spot), MatchPhaseConstraints.THROW_IN_STANDOFF,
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
	eng._start_restart("throw_in", 1, Vector2(30.0, 0.0), -1.0, false, facts)
	assert_true(_breach_ids().has(MatchPhaseConstraints.ID_OUT_SNAP),
		"a restart snapped mid-coast")


func test_the_restart_oracle_faults_a_wrong_out_kind() -> void:
	var eng := _engine(7125)
	var facts := _out_facts("goal_kick", 1, 0, Vector2(eng.L, 10.0), eng.L, 3.0, 0.0)
	facts["defender"] = 1
	eng.ball.last_touch_team = 0
	eng._start_restart("corner", 0, Vector2(eng.L, 0.0), -1.0, false, facts)
	assert_true(_breach_ids().has(MatchPhaseConstraints.ID_OUT_KIND),
		"a goal-line exit with the wrong restart kind slipped")


func test_the_restart_oracle_faults_a_spot_off_the_crossed_line() -> void:
	var eng := _engine(7126)
	var facts := _out_facts("corner", 0, 1, Vector2(eng.L, 10.0), eng.L, 3.0, 0.0)
	facts["defender"] = 1
	eng.ball.last_touch_team = 1
	eng._start_restart("corner", 0, Vector2(eng.L, 60.0), -1.0, false, facts)
	assert_true(_breach_ids().has(MatchPhaseConstraints.ID_OUT_SPOT),
		"a corner on the wrong flag slipped")


func test_a_clean_out_restart_is_silent() -> void:
	var eng := _engine(7127)
	var facts := _out_facts("throw_in", 1, 0, Vector2(30.0, 0.0), 0.0, 2.5, 0.04)
	eng.ball.last_touch_team = 0
	eng._start_restart("throw_in", 1, Vector2(30.0, 0.0), -1.0, false, facts)
	assert_false(_breach_ids().has(MatchPhaseConstraints.ID_OUT_KIND),
		"a clean out restart reported %s" % JSON.stringify(_breach_ids()))
	assert_false(_breach_ids().has(MatchPhaseConstraints.ID_OUT_SNAP),
		"a clean out restart snapped early")
	assert_false(_breach_ids().has(MatchPhaseConstraints.ID_OUT_SPOT),
		"a clean out restart moved its spot")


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
