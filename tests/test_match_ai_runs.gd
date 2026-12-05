extends GdToolsTest


func _engine(seed_in: int) -> MatchEngine:
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.verbose = false
	eng.phase = "play"
	eng.ball.owner_id = -1
	eng.ball.vel = Vector2.ZERO
	eng.possession_team = 0
	return eng


func _by_role(eng: MatchEngine, t: int, role: String):
	for p in eng.players:
		if p.team == t and p.role == role:
			return p
	return null


func _setup_attack(eng: MatchEngine) -> Array:
	var carrier = _by_role(eng, 0, "CAM")
	carrier.pos = eng.to_world(0, Vector2(0.62, 0.5))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.possession_team = 0
	var rw = _by_role(eng, 0, "RW")
	var lw = _by_role(eng, 0, "LW")
	rw.pos = eng.to_world(0, Vector2(0.78, 0.82))
	lw.pos = eng.to_world(0, Vector2(0.78, 0.18))
	return [carrier, rw, lw]


func test_proactive_runs_commit_and_respect_the_budget() -> void:
	var eng := _engine(9201)
	_setup_attack(eng)
	eng.brain._update_shapes()
	var active := 0
	for p in eng.players:
		if p.team == 0 and str(p.run_kind) in MatchAIRuns.PROACTIVE and eng.clock < p.run_until:
			active += 1
	assert_gte(active, 1, "no proactive runner committed in the attacking half")
	assert_lte(active, MatchMovementParams.RUN_BUDGET,
		"%d runners exceeded the %d budget" % [active, MatchMovementParams.RUN_BUDGET])


func test_a_committed_run_is_onside() -> void:
	var eng := _engine(9202)
	_setup_attack(eng)
	eng.brain._update_shapes()
	for p in eng.players:
		if p.team == 0 and str(p.run_kind) in MatchAIRuns.PROACTIVE:
			var line: float = eng.brain.pq.offside_line(0)
			assert_lte(eng.attacking_x(0, p.run_to), line + 0.6,
				"a %s run committed past the offside line" % str(p.run_kind))


func test_a_run_cancels_on_turnover() -> void:
	var eng := _engine(9203)
	_setup_attack(eng)
	eng.brain._update_shapes()
	var runner = null
	for p in eng.players:
		if p.team == 0 and str(p.run_kind) in MatchAIRuns.PROACTIVE:
			runner = p
			break
	assert_not_null(runner, "no runner committed to cancel")
	eng.possession_team = 1
	var opponent = _by_role(eng, 1, "ST")
	eng.ball.owner_id = opponent.id
	eng.ball.pos = opponent.pos
	eng.brain.runs.advance()
	assert_eq(str(runner.run_kind), "", "a proactive run survived a turnover")


func test_a_run_cancels_when_it_expires() -> void:
	var eng := _engine(9204)
	_setup_attack(eng)
	eng.brain._update_shapes()
	var runner = null
	for p in eng.players:
		if p.team == 0 and str(p.run_kind) in MatchAIRuns.PROACTIVE:
			runner = p
			break
	assert_not_null(runner, "no runner committed to expire")
	eng.clock = runner.run_until + 0.01
	eng.brain.runs.advance()
	assert_eq(str(runner.run_kind), "", "an expired run was not cleared")


func test_a_cooldown_blocks_an_immediate_rerun() -> void:
	var eng := _engine(9205)
	_setup_attack(eng)
	eng.brain._update_shapes()
	var runner = null
	for p in eng.players:
		if p.team == 0 and str(p.run_kind) in MatchAIRuns.PROACTIVE:
			runner = p
			break
	assert_not_null(runner, "no runner committed")
	var until_before: float = runner.run_until
	eng.clock = runner.run_until + 0.01
	eng.brain.runs.advance()
	eng.brain._update_shapes()
	assert_gte(runner.run_cooldown, eng.clock - 2.0, "the cooldown was not set after a run")
	assert_true(runner.run_cooldown > eng.clock or str(runner.run_kind) == "",
		"the same body immediately reran inside its cooldown (run_until %.1f)" % until_before)


func test_rest_defenders_stay_behind_the_ball() -> void:
	var eng := _engine(9206)
	var carrier = _by_role(eng, 0, "CAM")
	carrier.pos = eng.to_world(0, Vector2(0.80, 0.5))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.possession_team = 0
	eng.brain._update_shapes()
	var ball_depth: float = eng.attacking_x(0, eng.ball.pos)
	for role in ["RCB", "LCB", "RDM", "LDM"]:
		var p = _by_role(eng, 0, role)
		assert_lte(eng.attacking_x(0, p.target), ball_depth - 1.0,
			"%s did not hold behind an attacking-third ball" % role)


func test_best_pass_feeds_an_active_runner() -> void:
	var eng := _engine(9207)
	var pair := _setup_attack(eng)
	var carrier = pair[0]
	var rw = pair[1]
	rw.run_kind = "behind"
	rw.run_to = rw.pos + Vector2(8.0, 0.0)
	rw.run_until = eng.clock + 2.0
	var lead: Variant = eng.brain.on_ball._run_lead(rw, 0.4)
	assert_not_null(lead, "an active behind run found no lead pass")
	var point: Vector2 = lead
	assert_gt(eng.attacking_x(0, point), eng.attacking_x(0, rw.pos) - 0.5,
		"the lead pass did not aim into the runner's path")
	assert_lte(eng.attacking_x(0, point), eng.brain.pq.offside_line(0) + 0.6,
		"the lead pass to a runner was offside")


func test_pass_reception_is_not_a_proactive_run() -> void:
	var eng := _engine(9208)
	var pair := _setup_attack(eng)
	var carrier = pair[0]
	var st = _by_role(eng, 0, "ST")
	eng.pass_ball(carrier, st.pos, false, st, "pass")
	assert_eq(str(st.run_kind), "receive",
		"a pass reception was not marked receive")
	assert_null(eng.brain.on_ball._run_lead(st, 0.4),
		"a pass reception was treated as a proactive run")
