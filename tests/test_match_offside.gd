extends GdToolsTest


func _eng(seed_in: int = 61) -> MatchEngine:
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
	var eng := _eng(6001)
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
	var eng := _eng(6002)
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
	var eng := _eng(6003)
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
	var eng := _eng(6004)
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
	var eng := _eng(6005)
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
	var eng := _eng(6005)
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
	var eng := _eng(6005)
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
	var eng := _eng(6006)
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
	var eng := _eng(6007)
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
		var eng := _eng(6010)
		var team: int = int(pair[1])
		eng._start_restart(str(pair[0]), team, Vector2(5.5 if team == 0 else 100.0, 34.0))
		eng._execute_restart()
		assert_eq(eng.offside_phase_team, -1, "a %s opened a new offside phase" % pair[0])
		for p in eng.players:
			assert_false(p.offside_flag, "a %s flagged a player" % pair[0])


func test_a_kick_off_and_free_kick_use_the_test() -> void:
	for pair in [["kickoff", 0], ["free_kick", 1]]:
		var eng := _eng(6013)
		var team: int = int(pair[1])
		var spot := Vector2(52.5, 34.0)
		if str(pair[0]) == "free_kick":
			spot = Vector2(60.0 if team == 0 else 45.0, 34.0)
		eng._start_restart(str(pair[0]), team, spot)
		eng._execute_restart()
		assert_eq(eng.offside_phase_team, team,
			"a %s did not run the offside test for the kicking side" % pair[0])


func test_one_whistle_counts_once_and_clears_every_flag() -> void:
	var eng := _eng(6016)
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
	var eng := _eng(6018)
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
	var eng := _eng(6020)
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
	var eng := _eng(6021)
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
	assert_true(_breach_ids().has(MatchPhaseOffside.ID_POSITION),
		"a flag against an onside position slipped")
	MatchPhaseConstraints.enabled = false


func _breach_ids() -> Array:
	var out: Array = []
	for item in MatchPhaseOffside.breaches():
		out.append(str(item.get("id", "")))
	return out


func test_the_oracle_faults_a_flag_kept_after_the_whistle() -> void:
	var eng := _eng(6022)
	MatchPhaseConstraints.enabled = true
	MatchPhaseOffside.clear()
	var p = _outfield(eng, 0)
	p.offside_flag = true
	MatchPhaseOffside.audit(eng, "whistle")
	MatchPhaseOffside.audit(eng, "restart", {"kind": "free_kick"})
	assert_true(_breach_ids().has(MatchPhaseOffside.ID_ONE_WHISTLE),
		"a kept flag after the whistle slipped")
	assert_true(_breach_ids().has(MatchPhaseOffside.ID_RESTART),
		"a kept flag into a restart slipped")
	MatchPhaseConstraints.enabled = false


func test_the_oracle_faults_a_claim_that_kept_the_phase() -> void:
	var eng := _eng(6023)
	MatchPhaseConstraints.enabled = true
	MatchPhaseOffside.clear()
	var defender = _outfield(eng, 1)
	eng.offside_phase_team = 0
	MatchPhaseOffside.audit(eng, "claim", {"claimant": defender.id, "phase_team": 0})
	assert_true(_breach_ids().has(MatchPhaseOffside.ID_RESET),
		"a defender's claim that kept the phase slipped")
	MatchPhaseConstraints.enabled = false


func test_the_oracle_is_off_unless_enabled() -> void:
	var eng := _eng(6024)
	MatchPhaseConstraints.enabled = false
	MatchPhaseOffside.clear()
	var p = _outfield(eng, 0)
	p.offside_flag = true
	var found := MatchPhaseOffside.audit(eng, "whistle")
	assert_true(found.is_empty(), "the oracle ran while switched off")


func test_an_obstructed_sight_line_whistles() -> void:
	var eng := _eng(6025)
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
	var eng := _eng(6026)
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
	var eng := _eng(6027)
	var flagged = _outfield(eng, 0)
	flagged.offside_flag = true
	flagged.pos = Vector2(90.0, 34.0)
	eng.ball.pos = flagged.pos
	eng.ball.last_touch_team = 0
	eng._header(flagged)
	assert_eq(_events(eng, "offside"), 1, "a flagged header was not called offside")


func test_segment_helpers_handle_degenerate_points() -> void:
	var eng := _eng(6028)
	var p = Vector2(3.0, 4.0)
	assert_eq(eng._segment_distance(p, p, p), 0.0, "a zero-length segment lost its point")
	assert_false(eng._on_segment(p, p, p), "a zero-length segment reported an interior")
	assert_eq(eng._closing_speed(eng.players[0], eng.players[0]), 0.0,
		"the closing speed of a body with itself was not zero")

