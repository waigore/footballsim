extends GdToolsTest


const PRESS_VALUES := ["standard", "high", "trigger", ""]
const MARK_VALUES := ["zonal", "man", "sweeper", ""]


func test_the_band_formula_holds_over_a_seeded_style_grid() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7201
	for i in range(160):
		var style := {
			"press": rng.randf(),
			"press_trigger": PRESS_VALUES[rng.randi_range(0, PRESS_VALUES.size() - 1)],
			"marking": MARK_VALUES[rng.randi_range(0, MARK_VALUES.size() - 1)],
		}
		var expected := 30.0 if str(style["marking"]) == "man" else 26.0
		assert_almost_eq(MatchMarking.band(style), expected, 0.001,
			"sample %d read the wrong marking band" % i)
		var depth := rng.randf_range(0.0, 105.0)
		var triggered := rng.randf() < 0.5
		assert_almost_eq(MatchAIBlock.press_travel(style),
			MarkingConstraints.expected_travel(style), 0.001,
			"sample %d drifted on press travel" % i)
		assert_eq(MatchPressBudget.of(style, depth, triggered),
			MarkingConstraints.expected_budget(style, depth, triggered),
			"sample %d drifted on the press budget" % i)


func test_every_plant_is_caught_and_the_control_passes() -> void:
	MarkingConstraints.enabled = true
	var text := FileAccess.get_file_as_string("res://data/marking_plants.json")
	var parsed: Variant = JSON.parse_string(text)
	assert_true(parsed is Dictionary, "the marking plant corpus did not parse")
	var plants: Array = (parsed as Dictionary).get("plants", [])
	assert_gte(plants.size(), 1, "the marking plant corpus is empty")
	var controls := 0
	for raw in plants:
		var plant: Dictionary = raw
		MarkingConstraints.clear()
		var result: Dictionary = MarkingConstraints.audit(str(plant["scope"]),
			plant.get("overrides", {}))
		if bool(plant.get("miss", false)):
			controls += 1
			assert_true(bool(result["ok"]), "the must-miss control %s was caught" % str(plant["name"]))
			continue
		assert_false(bool(result["ok"]), "the plant %s was not caught" % str(plant["name"]))
		var ids: Array = []
		for breach_value in result["breaches"]:
			ids.append(str((breach_value as Dictionary)["id"]))
		for expected in plant["expected"]:
			assert_true(ids.has(str(expected)), "the plant %s did not report %s"
				% [str(plant["name"]), str(expected)])
	assert_gte(controls, 1, "the corpus has no control plant")
	MarkingConstraints.enabled = false
	MarkingConstraints.clear()


func test_seeded_wired_matches_stay_closed_and_breach_free() -> void:
	MarkingConstraints.enabled = true
	MarkingConstraints.clear()
	for seed_value in range(24):
		var eng := MatchEngine.new(4000 + seed_value)
		eng.phase = "play"
		for raw_minute in [6, 15, 28, 41, 54, 67, 80, 90]:
			var minute: int = int(raw_minute)
			eng.clock = float(minute) * 60.0
			var team: int = (seed_value + minute) % 2
			eng.manager.on_event("goal", {"team": team})
			if minute % 3 == 0:
				eng.manager.on_event("card", {"team": 1 - team, "red": minute == 67})
			eng.manager.on_event("opponent_tactics", {"team": 1 - team})
			eng.manager.tick(60.0)
		for t in range(2):
			var style: Dictionary = eng.style_of(t)
			assert_true(Tactics.PRESS_TRIGGERS.has(str(style["press_trigger"])),
				"seed %d team %d used an open trigger" % [seed_value, t])
			assert_true(Tactics.MARKING_MODES.has(str(style["marking"])),
				"seed %d team %d used an open marking" % [seed_value, t])
	assert_true(MarkingConstraints.breaches().is_empty(),
		"the seeded matches broke a marking invariant: %s" % str(MarkingConstraints.breaches()))
	MarkingConstraints.enabled = false
	MarkingConstraints.clear()
