extends GdToolsTest


const PRESS_VALUES := ["standard", "high", "trigger", ""]
const MARK_VALUES := ["zonal", "man", "sweeper", ""]


func _restore() -> void:
	MarkingConstraints.enabled = false
	MarkingConstraints.assert_on_breach = false
	MarkingConstraints.clear()


func _board_run(seed_in: int, script: Array) -> Dictionary:
	var sheet := MatchDugoutSheet.new(seed_in, 0.0, [0, 0], "ENG-MUN1", "ENG-MCI1")
	sheet.phase = "play"
	for raw in script:
		var step: Dictionary = raw
		sheet.clock = float(int(step["minute"])) * 60.0
		for raw_event in step.get("events", []):
			var event: Dictionary = raw_event
			sheet.manager.on_event(str(event["kind"]), event.get("data", {}))
		sheet.manager.tick(60.0)
	var styles: Array = []
	var boards: Array = []
	var changes: Array = []
	for t in range(2):
		styles.append(sheet.style_of(t))
		boards.append(sheet.manager.tactics_for(t).to_dict())
		changes.append(int(sheet.manager.changes[t]))
	return {"styles": styles, "boards": boards, "changes": changes}


func test_the_pickup_band_belongs_to_the_marking_side() -> void:
	assert_almost_eq(MatchMarking.band({"marking": "man"}), 30.0, 0.001, "man marking lost its band")
	assert_almost_eq(MatchMarking.band({"marking": "zonal"}), 26.0, 0.001, "zonal marking lost its band")
	assert_almost_eq(MatchMarking.band({}), 26.0, 0.001, "a missing instruction did not read as zonal")
	assert_almost_eq(MatchMarking.band({"marking": "trigger"}), 26.0, 0.001,
		"an unknown instruction did not read as zonal")
	MarkingConstraints.enabled = true
	MarkingConstraints.clear()
	assert_true(MarkingConstraints.audit("band", {"marking": "man", "band": 30.0})["ok"],
		"the oracle rejected a correct man band")
	assert_true(MarkingConstraints.audit("band", {"marking": "zonal", "band": 26.0})["ok"],
		"the oracle rejected a correct zonal band")
	assert_false(MarkingConstraints.audit("band", {"marking": "man", "band": 26.0})["ok"],
		"the oracle accepted a man side on the zonal band")
	_restore()


func test_the_high_trigger_changes_travel_budget_and_shade() -> void:
	var standard := {"press": 0.5, "press_trigger": "standard"}
	var high := {"press": 0.5, "press_trigger": "high"}
	assert_almost_eq(MarkingConstraints.expected_travel(standard), 11.5, 0.001,
		"standard travel drifted")
	assert_almost_eq(MarkingConstraints.expected_travel(high), 15.5, 0.001,
		"high did not add four metres")
	assert_eq(MarkingConstraints.expected_budget(high, 40.0, false), 2,
		"high did not buy a second presser away from the own third")
	assert_eq(MarkingConstraints.expected_budget(high, 20.0, false), 1,
		"high sent a second presser in the own third")
	assert_eq(MarkingConstraints.expected_budget(standard, 40.0, true), 2,
		"a live press cue did not buy the second presser")
	assert_eq(MarkingConstraints.expected_budget(standard, 40.0, false), 1,
		"a quiet standard press sent two")
	assert_false(MarkingConstraints.expected_shading(high, 60.0), "shading began on the boundary")
	assert_true(MarkingConstraints.expected_shading(high, 61.0), "high never shaded the outlet")
	assert_false(MarkingConstraints.expected_shading(standard, 61.0), "standard shaded an outlet")
	MarkingConstraints.enabled = true
	MarkingConstraints.clear()
	assert_true(MarkingConstraints.audit("press", {"style": high, "ball_depth": 40.0,
		"travel": 15.5, "budget": 2})["ok"], "the oracle rejected the high press")
	assert_false(MarkingConstraints.audit("press", {"style": high, "ball_depth": 20.0,
		"budget": 2})["ok"], "the oracle accepted two pressers in the own third")
	_restore()


func test_apply_rejects_invalid_and_noop_writes() -> void:
	var t := Tactics.new()
	assert_eq(t.apply({"opposition": {"press": "trigger"}}).size(), 0,
		"the inert trigger value was accepted")
	assert_eq(t.apply({"opposition": {"marking": "sweeper"}}).size(), 0,
		"an unknown marking value was accepted")
	var labels: Array = t.apply({"opposition": {"press": "high", "marking": "man"}})
	assert_true(labels.has("high press trigger"), "the high trigger label is missing: %s" % str(labels))
	assert_true(labels.has("man marking"), "the man marking label is missing: %s" % str(labels))
	assert_false(str(labels).contains("opposition"), "apply emitted a raw key: %s" % str(labels))
	assert_eq(t.apply({"opposition": {"press": "high", "marking": "man"}}).size(), 0,
		"a no-op defending write emitted a label")
	assert_eq(t.style()["press_trigger"], "high", "the press trigger never reached the style")
	assert_eq(t.style()["marking"], "man", "the marking never reached the style")
	var summary: Array = t.describe()
	assert_true(summary.has("high press trigger"), "describe lost the high trigger")
	assert_true(summary.has("man marking"), "describe lost man marking")
	var restored := Tactics.new()
	restored.from_dict(t.to_dict())
	assert_eq(restored.style()["press_trigger"], "high", "the trigger did not round-trip")
	assert_eq(restored.style()["marking"], "man", "the marking did not round-trip")
	var invalid := Tactics.new()
	invalid.from_dict({"opposition": {"press": "trigger", "marking": "sweeper"}})
	assert_eq(invalid.style()["press_trigger"], "standard", "an invalid snapshot value stayed live")
	assert_eq(invalid.style()["marking"], "zonal", "an invalid snapshot marking stayed live")


func test_club_kickoff_defaults_are_closed_and_follow_identity() -> void:
	for id in PLRepositoryDoors.shared().club_ids():
		var t := Tactics.from_team(PLRepositoryDoors.shared().club(id), ManagerData.profile(id))
		var style: Dictionary = t.style()
		assert_true(Tactics.PRESS_TRIGGERS.has(str(style["press_trigger"])),
			"%s opened on an open press trigger" % id)
		assert_true(Tactics.MARKING_MODES.has(str(style["marking"])),
			"%s opened on an open marking value" % id)
	var press := Tactics.defending_defaults({"style": {"press": 0.72, "aggression": 0.62}})
	assert_eq(press["press"], "high", "a high-pressing club did not open high")
	assert_eq(press["marking"], "man", "a high-aggression club did not open man")
	var calm := Tactics.defending_defaults({"style": {"press": 0.50, "aggression": 0.50}})
	assert_eq(calm["press"], "standard", "a calm club opened high")
	assert_eq(calm["marking"], "zonal", "a calm club opened man")
	var bou := Tactics.from_team(PLRepositoryDoors.shared().club("ENG-BOU1"), ManagerData.profile("ENG-BOU1"))
	assert_eq(bou.style()["press_trigger"], "high", "the relentless presser lost his trigger")
	assert_eq(bou.style()["marking"], "man", "the relentless presser lost his marking")


func test_the_dugout_emits_closed_values_within_the_cap() -> void:
	MarkingConstraints.enabled = true
	MarkingConstraints.clear()
	for seed_value in range(16):
		var script: Array = []
		for minute in [12, 31, 55, 72, 86]:
			script.append({"minute": minute, "events": [
				{"kind": "goal", "data": {"team": seed_value % 2}},
				{"kind": "card", "data": {"team": 1 - seed_value % 2, "red": minute == 72}},
			]})
		var out := _board_run(2000 + seed_value, script)
		for t in range(2):
			var style: Dictionary = out["styles"][t]
			assert_true(Tactics.PRESS_TRIGGERS.has(str(style["press_trigger"])),
				"seed %d emitted an open press trigger" % seed_value)
			assert_true(Tactics.MARKING_MODES.has(str(style["marking"])),
				"seed %d emitted an open marking value" % seed_value)
			assert_lte(int(out["changes"][t]), MatchManager.TACTICS_CAP,
				"seed %d broke the change cap" % seed_value)
	assert_true(MarkingConstraints.breaches().is_empty(),
		"the wired dugout broke a marking invariant: %s" % str(MarkingConstraints.breaches()))
	_restore()


func test_the_same_seed_replays_the_same_boards() -> void:
	var first := _replay(3100)
	var second := _replay(3100)
	assert_eq(str(first), str(second), "the same seed produced different defending boards")


func _replay(seed_value: int) -> Array:
	var script: Array = []
	for minute in [8, 19, 34, 47, 63, 78, 88]:
		script.append({"minute": minute,
			"events": [{"kind": "goal", "data": {"team": minute % 2}}]})
	var out := _board_run(seed_value, script)
	var lines: Array = []
	for t in range(2):
		var board: Dictionary = out["boards"][t]
		lines.append(board["opposition"])
		lines.append(int(out["changes"][t]))
	return lines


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
		var script: Array = []
		for raw_minute in [6, 15, 28, 41, 54, 67, 80, 90]:
			var minute: int = int(raw_minute)
			var team: int = (seed_value + minute) % 2
			var events: Array = [{"kind": "goal", "data": {"team": team}}]
			if minute % 3 == 0:
				events.append({"kind": "card",
					"data": {"team": 1 - team, "red": minute == 67}})
			events.append({"kind": "opponent_tactics", "data": {"team": 1 - team}})
			script.append({"minute": minute, "events": events})
		var out := _board_run(4000 + seed_value, script)
		for t in range(2):
			var style: Dictionary = out["styles"][t]
			assert_true(Tactics.PRESS_TRIGGERS.has(str(style["press_trigger"])),
				"seed %d team %d used an open trigger" % [seed_value, t])
			assert_true(Tactics.MARKING_MODES.has(str(style["marking"])),
				"seed %d team %d used an open marking" % [seed_value, t])
	assert_true(MarkingConstraints.breaches().is_empty(),
		"the seeded matches broke a marking invariant: %s" % str(MarkingConstraints.breaches()))
	MarkingConstraints.enabled = false
	MarkingConstraints.clear()
