extends GdToolsTest


const PLANT_PATH := "res://data/dugout_plants.json"


func after_each() -> void:
	DugoutConstraints.enabled = false
	DugoutConstraints.assert_on_breach = false
	DugoutConstraints.clear()


func test_the_plants_are_caught_and_the_control_passes() -> void:
	DugoutConstraints.enabled = true
	DugoutConstraints.clear()
	var text := FileAccess.get_file_as_string(PLANT_PATH)
	var parsed: Variant = JSON.parse_string(text)
	assert_true(parsed is Dictionary, "the dugout plant corpus did not parse")
	var plants: Array = (parsed as Dictionary).get("plants", [])
	var controls := 0
	for raw in plants:
		var plant: Dictionary = raw
		DugoutConstraints.clear()
		var result: Dictionary = DugoutConstraints.audit(str(plant["scope"]),
			plant.get("overrides", {}))
		if bool(plant.get("miss", false)):
			controls += 1
			assert_true(bool(result["ok"]), "the must-miss control %s was caught" % str(plant["name"]))
			continue
		assert_false(bool(result["ok"]), "the plant %s was not caught" % str(plant["name"]))
		var ids: Array = []
		for row in result.get("breaches", []):
			ids.append(str((row as Dictionary).get("id", "")))
		for expected in plant["expected"]:
			assert_true(ids.has(str(expected)), "the plant %s did not report %s"
				% [str(plant["name"]), str(expected)])
	assert_gte(controls, 1, "the corpus has no control plant")

func test_a_clamped_mentality_shift_is_a_noop() -> void:
	var t := Tactics.from_team(PLRepositoryPlayers.shared().team("ENG-MUN1"), ManagerData.profile("ENG-MUN1"))
	t.mentality = "very_defensive"
	var labels: Array = t.apply({"mentality_shift": -1})
	assert_true(labels.is_empty(), "a clamped mentality still labelled: %s" % str(labels))
	assert_eq(t.mentality, "very_defensive", "mentality drifted on a clamp")


func test_unchanged_time_wasting_is_a_noop() -> void:
	var t := Tactics.from_team(PLRepositoryPlayers.shared().team("ENG-MCI1"), ManagerData.profile("ENG-MCI1"))
	t.time_wasting = 0.0
	var labels: Array = t.apply({"time_wasting": 0.0})
	assert_true(labels.is_empty(), "play on still labelled a no-op: %s" % str(labels))


func test_goal_for_while_trailing_does_not_drop_mentality() -> void:
	var change: Dictionary = TestMatchEnvelope.dugout_choose(9901, 3600.0, [0, 2],
		{"levers": []}, "goal_for")
	assert_true(change.is_empty(), "goal_for still proposed a trailing drop: %s" % str(change))
	DugoutConstraints.enabled = true
	DugoutConstraints.clear()
	assert_true(DugoutConstraints.audit("poll", {
		"trigger": "goal_for", "margin": -2, "dropped_while_trailing": false})["ok"],
		"a sane goal_for poll still breached")


func test_yellow_cards_do_not_move_the_board() -> void:
	var facts := TestMatchEnvelope.dugout_yellow_card(9902, 2400.0)
	assert_eq(int(facts["after"]), int(facts["before"]), "a yellow still spent a tactics change")


func test_an_early_red_bypasses_the_lockout() -> void:
	var facts := TestMatchEnvelope.dugout_early_red(5000, 40, 480.0)
	assert_true((facts["wrong"] as Array).is_empty(),
		"an early red did not record its reason: %s" % str(facts["wrong"]))
	assert_gte(int(facts["reacted"]), 2, "no manager reshaped after an early red")


func test_the_poll_never_fires_phase() -> void:
	var facts := TestMatchEnvelope.dugout_poll(9903, 3600.0, [0, 1], 0.90, 5, 120.0)
	for reason in facts["reasons"]:
		assert_ne(str(reason), "phase", "the poll still emitted phase")


func test_preferred_levers_amplify_chasing() -> void:
	var change: Dictionary = TestMatchEnvelope.dugout_choose(9904, 4500.0, [0, 1],
		{"levers": ["mentality", "press", "line", "formation"], "risk": 0.70}, "chasing")
	assert_eq(int(change.get("mentality_shift", 0)), 2, "mentality lever did not amplify")
	assert_gte(float(change.get("press_delta", 0.0)), 0.06, "press lever did not push")
	assert_gte(float(change.get("line_delta", 0.0)), 0.08, "line lever did not push")
	assert_true(change.has("formation"), "formation lever did not gamble a shape")


func test_reason_survives_a_snapshot() -> void:
	var facts := TestMatchEnvelope.dugout_snapshot_reason(9905, 9906, 3600.0,
		{"press_delta": 0.05}, "chasing")
	assert_eq(str(facts["other_decisions"]), str(facts["orig_decisions"]),
		"decisions did not round-trip")
	assert_eq(str(facts["reason"]), "chasing", "reason was lost across the snapshot")
	DugoutConstraints.enabled = true
	DugoutConstraints.clear()
	assert_true(DugoutConstraints.audit("snapshot", {
		"before": facts["before"], "after": facts["after"]})["ok"],
		"a clean snapshot still breached")


func test_momentum_alone_does_not_change_decisions() -> void:
	var facts := TestMatchEnvelope.dugout_momentum_isolation(9910, 4500.0, [0, 1],
		[0.95, -0.95], [0.0, 0.0], 0.50)
	assert_eq(str(facts["decisions_a"]), str(facts["decisions_b"]),
		"momentum alone changed dugout decisions")
	assert_eq(str(facts["board_a"]), str(facts["board_b"]),
		"momentum alone changed the tactics board")
	DugoutConstraints.enabled = true
	DugoutConstraints.clear()
	assert_true(DugoutConstraints.audit("momentum", {
		"momentum_only": true, "decision_changed": false})["ok"],
		"a clean momentum isolation still breached")


func test_the_toast_card_names_the_reason_cue() -> void:
	var hud := HudManagers.new(Color.BLACK, Color.WHITE, Color.WHITE, Color.GRAY)
	assert_eq(HudManagers.tactics_reason_cue("goal_against"), "CONCEDED",
		"conceded cue drifted")
	assert_eq(HudManagers.tactics_reason_cue("red_against"), "DOWN TO TEN",
		"down-to-ten cue drifted")
	assert_eq(HudManagers.tactics_reason_cue("et_break"), "EXTRA TIME",
		"extra-time cue drifted")
	hud.card = {"type": "tactics", "reason": "chasing", "changes": ["more pressing"],
		"formation": "4-3-3", "mentality": "attacking", "manager": "Pep", "team": 0, "minute": 78}
	assert_eq(hud._heading(), "CHASING", "the toast heading lost its reason cue")
