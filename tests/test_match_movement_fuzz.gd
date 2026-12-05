extends GdToolsTest


const SEEDS := 40
const PLANTS := "data/match_movement_plants.json"

const SHAPES := ["4-2-3-1", "4-3-3", "3-5-2", "5-3-2", "4-4-2", "3-4-3", "4-1-4-1"]
const MARKINGS := ["zonal", "man"]
const TRIGGERS := ["standard", "high"]


func before_all() -> void:
	MatchMovementConstraints.enabled = true
	MatchMovementConstraints.assert_on_breach = false
	MatchMovementConstraints.clear()


func after_all() -> void:
	MatchMovementConstraints.enabled = false
	MatchMovementConstraints.assert_on_breach = false
	MatchMovementConstraints.clear()


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _json_object(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _scenario(seed_in: int) -> MatchEngine:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_in
	var formation: String = SHAPES[rng.randi_range(0, SHAPES.size() - 1)]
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


func test_seeded_open_play_holds_the_hard_facts() -> void:
	for seed_in in range(1, SEEDS + 1):
		var eng := _scenario(seed_in)
		eng.brain._update_shapes()
		var report := MatchMovementConstraints.audit(eng, "open")
		assert_true(bool(report.get("ok", false)),
			"seed %d reported %s" % [seed_in, JSON.stringify(_ids(report))])


func test_every_formation_splits_into_lines_under_seed() -> void:
	for formation in SHAPES:
		var eng := _scenario(7001)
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
	for raw in _json_object(PLANTS).get("plants", []):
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
