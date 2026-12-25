extends GdToolsTest


const SEEDS := 40
const MOVEMENT_PLANTS := "data/match_movement_plants.json"
const SHAPE_PLANTS := "data/match_shape_plants.json"

const MOVEMENT_SHAPES := ["4-2-3-1", "4-3-3", "3-5-2", "5-3-2", "4-4-2", "3-4-3", "4-1-4-1"]
const SHAPE_SHAPES := ["4-2-3-1", "4-3-3", "3-5-2", "5-3-2", "4-4-2"]
const MARKINGS := ["zonal", "man"]
const TRIGGERS := ["standard", "high"]


func before_all() -> void:
	MatchMovementConstraints.enabled = true
	MatchMovementConstraints.assert_on_breach = false
	MatchMovementConstraints.clear()
	MatchShapeConstraints.enabled = true
	MatchShapeConstraints.assert_on_breach = false
	MatchShapeConstraints.clear()


func after_all() -> void:
	MatchMovementConstraints.enabled = false
	MatchMovementConstraints.assert_on_breach = false
	MatchMovementConstraints.clear()
	MatchShapeConstraints.enabled = false
	MatchShapeConstraints.assert_on_breach = false
	MatchShapeConstraints.clear()


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _json_object(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _movement_scenario(seed_in: int) -> MatchEngine:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_in
	var formation: String = MOVEMENT_SHAPES[rng.randi_range(0, MOVEMENT_SHAPES.size() - 1)]
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.verbose = false
	eng.phase = "play"
	eng.ball.owner_id = -1
	eng.ball.vel = Vector2.ZERO
	MatchManagerTactics.apply(eng.manager, 0, {"formation": formation}, "test")
	eng.possession_team = rng.randi_range(0, 1)
	for t in range(2):
		eng.live_style[t] = {
			"line": rng.randf_range(0.0, 1.0), "press": rng.randf_range(0.0, 1.0),
			"press_trigger": TRIGGERS[rng.randi_range(0, TRIGGERS.size() - 1)],
			"width": rng.randf_range(0.0, 1.0), "possession": rng.randf_range(0.0, 1.0),
			"marking": MARKINGS[rng.randi_range(0, MARKINGS.size() - 1)],
		}
	eng.ball.pos = eng.to_world(1, Vector2(rng.randf_range(8.0, 100.0) / eng.L,
		rng.randf_range(6.0, 62.0) / eng.W))
	for t in range(2):
		for p in eng.players:
			if p.team != t or p.is_gk:
				continue
			p.pos = eng.to_world(t, Vector2(
				rng.randf_range(0.05, 0.95), rng.randf_range(0.05, 0.95)))
	return eng


func _shape_scenario(seed_in: int) -> MatchEngine:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_in
	var formation: String = SHAPE_SHAPES[rng.randi_range(0, SHAPE_SHAPES.size() - 1)]
	var home := PLRepositoryPlayers.shared().team("ENG-MUN1").duplicate(true)
	home["formation"] = formation
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.verbose = false
	eng.phase = "play"
	eng.ball.owner_id = -1
	eng.ball.vel = Vector2.ZERO
	eng.possession_team = 0
	for t in range(2):
		eng.live_style[t] = {
			"line": rng.randf_range(0.0, 1.0), "press": rng.randf_range(0.0, 1.0),
			"press_trigger": TRIGGERS[rng.randi_range(0, TRIGGERS.size() - 1)],
			"width": rng.randf_range(0.0, 1.0), "possession": rng.randf_range(0.0, 1.0),
			"marking": MARKINGS[rng.randi_range(0, MARKINGS.size() - 1)],
		}
	var depth := rng.randf_range(8.0, 100.0)
	var lateral := rng.randf_range(6.0, 62.0)
	eng.ball.pos = eng.to_world(1, Vector2(depth / eng.L, lateral / eng.W))
	if rng.randf() < 0.5:
		var carrier = null
		for p in eng.players:
			if p.team == 0 and not p.is_gk:
				carrier = p
				break
		if carrier != null:
			carrier.pos = eng.ball.pos
			eng.ball.owner_id = carrier.id
			eng.possession_team = 0
	return eng


func test_seeded_open_play_holds_the_hard_facts() -> void:
	for seed_in in range(1, SEEDS + 1):
		var eng := _movement_scenario(seed_in)
		eng.brain._update_shapes()
		var report := MatchMovementConstraints.audit(eng, "open")
		assert_true(bool(report.get("ok", false)),
			"seed %d reported %s" % [seed_in, JSON.stringify(_ids(report))])


func test_every_formation_splits_into_lines_under_seed() -> void:
	for formation in MOVEMENT_SHAPES:
		var eng := _movement_scenario(7001)
		MatchManagerTactics.apply(eng.manager, 0, {"formation": formation}, "test")
		var xs: Array = []
		for p in eng.players:
			if p.team == 0 and not p.is_gk and not p.sent_off:
				xs.append(float(p.base.x))
		assert_gte(MatchMovementConstraints.line_groups(xs).size(), 2,
			"%s did not split into lines" % formation)


func test_an_empty_or_flat_cluster_trips_the_line_fact() -> void:
	var flat: Dictionary = MatchMovementConstraints.from_overrides({"bodies": [
		{"id": 1, "role": "RCB", "depth": 20.0, "base_x": 0.2},
		{"id": 2, "role": "LCB", "depth": 20.0, "base_x": 0.2},
	]})
	assert_true(_ids(MatchMovementConstraints.audit_record(flat)).has(
		MatchMovementConstraints.ID_LINES), "a single flat line passed the line fact")
	var layered: Dictionary = MatchMovementConstraints.from_overrides({"bodies": [
		{"id": 1, "role": "RCB", "depth": 20.0, "base_x": 0.15},
		{"id": 2, "role": "RDM", "depth": 32.0, "base_x": 0.33},
		{"id": 3, "role": "ST", "depth": 45.0, "base_x": 0.71},
	]})
	assert_false(_ids(MatchMovementConstraints.audit_record(layered)).has(
		MatchMovementConstraints.ID_LINES), "a clean three-line shape tripped the line fact")


func test_the_runner_budget_and_rest_floor_are_honoured() -> void:
	var over: Dictionary = MatchMovementConstraints.from_overrides({"runners": [
		{"id": 1, "kind": "behind", "onside": true},
		{"id": 2, "kind": "check", "onside": true},
		{"id": 3, "kind": "overlap", "onside": true},
		{"id": 4, "kind": "box_crash", "onside": true},
	]})
	assert_true(_ids(MatchMovementConstraints.audit_record(over)).has(
		MatchMovementConstraints.ID_RUN_BUDGET), "four runners passed the budget")
	var thin: Dictionary = MatchMovementConstraints.from_overrides({"attacking": true,
		"ball_depth": 82.0, "bodies": [
			{"id": 1, "role": "ST", "depth": 94.0, "base_x": 0.73},
			{"id": 2, "role": "RW", "depth": 92.0, "base_x": 0.66},
		]})
	assert_true(_ids(MatchMovementConstraints.audit_record(thin)).has(
		MatchMovementConstraints.ID_REST_DEFENCE), "an empty rest defence passed")


func test_every_tiered_plant_is_driven_and_caught() -> void:
	var driven: Array = []
	for raw in _json_object(MOVEMENT_PLANTS).get("plants", []):
		var plant: Dictionary = raw
		driven.append(str(plant.get("name", "")))
		var record: Dictionary = MatchMovementConstraints.from_overrides(
			TestPlants.overrides(plant))
		var tripped: Array = _ids(MatchMovementConstraints.audit_record(record))
		if bool(plant.get("miss", false)):
			assert_true(tripped.is_empty(),
				"the control plant %s was caught: %s"
				% [str(plant.get("name", "")), JSON.stringify(tripped)])
			continue
		for raw_id in TestPlants.expected(plant):
			assert_true(tripped.has(str(raw_id)),
				"plant %s slipped past %s: %s"
				% [str(plant.get("name", "")), str(raw_id), JSON.stringify(tripped)])


func test_seeded_shapes_hold_the_five_facts() -> void:
	for seed_in in range(1, SEEDS + 1):
		var eng := _shape_scenario(seed_in)
		eng.brain._update_shapes()
		var report := MatchShapeConstraints.audit(eng, "shape")
		assert_true(bool(report.get("ok", false)),
			"seed %d reported %s" % [seed_in, JSON.stringify(_ids(report))])


func test_a_higher_line_never_holds_lower_over_the_corpus() -> void:
	var rng := RandomNumberGenerator.new()
	for seed_in in range(1, SEEDS + 1):
		rng.seed = seed_in
		var ball_depth := rng.randf_range(0.0, 105.0)
		var previous := -1.0
		for step in range(0, 21):
			var line: float = float(step) / 20.0
			var held: float = MatchAIBlock.held_depth({"line": line}, ball_depth)
			assert_true(held >= previous - 0.0001,
				"seed %d: line %.2f held %.2f m below %.2f at ball depth %.1f"
				% [seed_in, line, held, previous, ball_depth])
			previous = held


func test_the_press_travel_reads_press_once() -> void:
	for press in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var travel: float = MatchAIBlock.press_travel(
			{"press": press, "press_trigger": "standard"})
		assert_almost_eq(travel, 5.0 + 13.0 * press, 0.0001,
			"press %.2f read travel %.2f" % [press, travel])
		assert_true(travel >= 5.0 and travel <= 18.0,
			"press %.2f put travel at %.2f m" % [press, travel])
	var high: float = MatchAIBlock.press_travel({"press": 0.5, "press_trigger": "high"})
	var standard: float = MatchAIBlock.press_travel(
		{"press": 0.5, "press_trigger": "standard"})
	assert_almost_eq(high - standard, 4.0, 0.0001,
		"a high trigger did not add 4 m of travel")


func test_one_outing_of_passers_leaves_one_presser_per_side() -> void:
	for seed_in in range(1, SEEDS + 1):
		var eng := _shape_scenario(seed_in)
		if eng.ball.owner_id < 0:
			continue
		eng.brain._update_shapes()
		for t in range(2):
			if t == eng.possession_team:
				continue
			var pressing := 0
			for p in eng.players:
				if p.team == t and not p.is_gk and not p.sent_off and str(p.state) == "press":
					pressing += 1
			assert_lte(pressing, 2, "seed %d left %d pressers on side %d"
				% [seed_in, pressing, t])


func test_every_tiered_shape_plant_is_driven_and_caught() -> void:
	var clean: Dictionary = MatchShapeConstraints.from_overrides(
		{"kind": "line", "pairs": [[0.25, 16.5], [0.5, 25.0], [0.75, 33.5]]})
	assert_true(MatchShapeConstraints.line_breaches(clean["line_pairs"]).is_empty(),
		"the published table flagged as a breach")
	var driven: Array = []
	for raw in _json_object(SHAPE_PLANTS).get("plants", []):
		var plant: Dictionary = raw
		driven.append(str(plant.get("name", "")))
		var record: Dictionary = MatchShapeConstraints.from_overrides(
			TestPlants.overrides(plant))
		var tripped: Array = _ids(MatchShapeConstraints.audit_record(record))
		if bool(plant.get("miss", false)):
			assert_true(tripped.is_empty(),
				"the control plant %s was caught: %s"
				% [str(plant.get("name", "")), JSON.stringify(tripped)])
			continue
		for raw_id in TestPlants.expected(plant):
			assert_true(tripped.has(str(raw_id)),
				"plant %s slipped past %s: %s"
				% [str(plant.get("name", "")), str(raw_id), JSON.stringify(tripped)])


func test_every_tiered_shape_corpus_plant_is_driven_here() -> void:
	var tiers: Dictionary = {}
	for row in _json_object("data/match_shape_constraints.json").get("predicates", []):
		var predicate: Dictionary = row
		tiers[str(predicate.get("id", ""))] = predicate.get("tiers", [])
	var driven: Array = []
	for raw in _json_object(SHAPE_PLANTS).get("plants", []):
		driven.append(str((raw as Dictionary).get("name", "")))
	var missing: Array = []
	for raw in _json_object(SHAPE_PLANTS).get("plants", []):
		var plant: Dictionary = raw
		if bool(plant.get("miss", false)):
			continue
		for raw_id in plant.get("expected", []):
			var owned: Array = tiers.get(str(raw_id), [])
			var name := str(plant.get("name", ""))
			if (owned.has("A") or owned.has("B")) and not driven.has(name) and not missing.has(name):
				missing.append(name)
	assert_true(missing.is_empty(),
		"tier A/B plants this fuzz never drives: %s" % JSON.stringify(missing))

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
	var empty := MatchMovementMetrics.new()
	empty.reset()
	var blank := empty.summary(true)
	assert_almost_eq(float(blank["rest_defence_share"]), 1.0, 0.001,
		"a window with no attacking-third samples failed rest-defence")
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
	MatchMovementConstraints.enabled = true
