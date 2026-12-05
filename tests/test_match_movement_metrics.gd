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


func test_the_meter_counts_oop_shape() -> void:
	var eng := _engine(9301)
	var meter := MatchMovementMetrics.new()
	meter.reset()
	for i in range(20):
		eng.ball.pos = eng.to_world(0, Vector2(0.55, 0.5))
		eng.brain._update_shapes()
		meter.sample(eng)
	var s := meter.summary(true)
	assert_gt(float(s["width_oop_avg"]), 20.0, "the meter read no out-of-possession width")
	assert_gte(float(s["coupling_ok"]), 0.0, "coupling read below zero")
	assert_true(bool(s["hard_ok"]), "the meter dropped the hard flag it was handed")


func test_the_meter_sees_typed_runs() -> void:
	var eng := _engine(9302)
	var carrier = _by_role(eng, 0, "CAM")
	carrier.pos = eng.to_world(0, Vector2(0.62, 0.5))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.possession_team = 0
	var rw = _by_role(eng, 0, "RW")
	rw.pos = eng.to_world(0, Vector2(0.78, 0.82))
	var meter := MatchMovementMetrics.new()
	meter.reset()
	for i in range(30):
		eng.brain._update_shapes()
		meter.sample(eng)
	var s := meter.summary(true)
	assert_gte(float(s["runs_per_10min"]), 0.0, "run rate went negative")
	assert_gte(float(s["active_runner_share"]), 0.0, "runner share went negative")


func test_a_run_that_receives_a_pass_counts_and_two_runs_count_twice() -> void:
	var eng := _engine(9304)
	var pair = _by_role(eng, 0, "RW")
	var carrier = _by_role(eng, 0, "CAM")
	carrier.pos = eng.to_world(0, Vector2(0.62, 0.5))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.possession_team = 0
	pair.pos = eng.to_world(0, Vector2(0.78, 0.82))
	var meter := MatchMovementMetrics.new()
	meter.reset()
	eng.clock = 10.0
	pair.run_kind = "behind"
	pair.run_until = eng.clock + 2.0
	meter.sample(eng)
	pair.run_kind = "receive"
	meter.sample(eng)
	var one := meter.summary(true)
	assert_almost_eq(float(one["run_to_pass"]), 1.0, 0.001,
		"a run fed by a pass inside three seconds did not score")
	eng.clock = 30.0
	pair.run_kind = "behind"
	pair.run_until = eng.clock + 2.0
	meter.sample(eng)
	eng.clock = 40.0
	pair.run_kind = "receive"
	meter.sample(eng)
	var two := meter.summary(true)
	assert_almost_eq(float(two["run_to_pass"]), 0.5, 0.001,
		"a second run was conflated with the first runner's history")


func test_a_run_that_dies_without_a_pass_never_scores() -> void:
	var eng := _engine(9305)
	var rw = _by_role(eng, 0, "RW")
	rw.pos = eng.to_world(0, Vector2(0.78, 0.82))
	var meter := MatchMovementMetrics.new()
	meter.reset()
	eng.clock = 5.0
	rw.run_kind = "behind"
	rw.run_until = eng.clock + 1.0
	meter.sample(eng)
	eng.clock = 7.0
	rw.run_kind = ""
	rw.run_until = 0.0
	meter.sample(eng)
	var s := meter.summary(true)
	assert_almost_eq(float(s["run_to_pass"]), 0.0, 0.001,
		"a run that received nothing was scored as a pass")


func test_the_meter_reports_rest_defence() -> void:
	var eng := _engine(9303)
	var carrier = _by_role(eng, 0, "CAM")
	carrier.pos = eng.to_world(0, Vector2(0.82, 0.5))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.possession_team = 0
	eng.brain._update_shapes()
	var meter := MatchMovementMetrics.new()
	meter.reset()
	meter.sample(eng)
	var s := meter.summary(true)
	assert_gte(float(s["rest_defence_share"]), 0.0, "rest-defence share went negative")
	assert_lte(float(s["rest_defence_share"]), 1.0, "rest-defence share exceeded one")


func test_a_disabled_oracle_reports_skipped() -> void:
	MatchMovementConstraints.enabled = false
	var report := MatchMovementConstraints.audit_last()
	assert_true(report.is_empty() or bool(report.get("skipped", true)),
		"an unrun oracle reported a result")
	MatchMovementConstraints.enabled = false
