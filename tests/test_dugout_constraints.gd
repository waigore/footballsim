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


func _last_reason(manager: MatchManager) -> String:
	var decisions: Array = manager.decisions
	if decisions.is_empty():
		return ""
	return str((decisions[decisions.size() - 1] as Dictionary).get("reason", ""))


func test_goal_for_while_trailing_does_not_drop_mentality() -> void:
	var sheet := MatchDugoutSheet.new(9901, 60.0, [0, 2])
	sheet.manager.profiles[0]["levers"] = []
	var change: Dictionary = MatchManagerTactics.choose(sheet.manager, 0, "goal_for")
	assert_true(change.is_empty(), "goal_for still proposed a trailing drop: %s" % str(change))
	DugoutConstraints.enabled = true
	DugoutConstraints.clear()
	assert_true(DugoutConstraints.audit("poll", {
		"trigger": "goal_for", "margin": -2, "dropped_while_trailing": false})["ok"],
		"a sane goal_for poll still breached")


func test_yellow_cards_do_not_move_the_board() -> void:
	var sheet := MatchDugoutSheet.new(9902, 40.0, [0, 0])
	var before := int(sheet.manager.changes[0])
	sheet.manager.on_event("card", {"team": 0, "red": false})
	assert_eq(int(sheet.manager.changes[0]), before,
		"a yellow still spent a tactics change")


func test_an_early_red_bypasses_the_lockout() -> void:
	var reacted := 0
	for i in range(40):
		var sheet := MatchDugoutSheet.new(5000 + i, 8.0, [0, 0])
		var before := int(sheet.manager.changes[0])
		sheet.manager.on_event("card", {"team": 0, "red": true})
		if int(sheet.manager.changes[0]) > before:
			reacted += 1
			assert_eq(_last_reason(sheet.manager), "red_against",
				"an early red did not record its reason")
	assert_gte(reacted, 2, "no manager reshaped after an early red")


func test_the_poll_never_fires_phase() -> void:
	var sheet := MatchDugoutSheet.new(9903, 60.0, [0, 1])
	for p in sheet.players:
		if p.team == 0 and not p.is_gk:
			p.stamina = 0.90
	for _i in range(5):
		sheet.manager.tick(120.0)
	var reasons: Array = []
	for row in sheet.manager.decisions:
		reasons.append(str((row as Dictionary).get("reason", "")))
	for reason in reasons:
		assert_ne(str(reason), "phase", "the poll still emitted phase")


func test_preferred_levers_amplify_chasing() -> void:
	var sheet := MatchDugoutSheet.new(9904, 75.0, [0, 1])
	sheet.manager.profiles[0]["levers"] = ["mentality", "press", "line", "formation"]
	sheet.manager.profiles[0]["risk"] = 0.70
	var change: Dictionary = MatchManagerTactics.choose(sheet.manager, 0, "chasing")
	assert_eq(int(change.get("mentality_shift", 0)), 2, "mentality lever did not amplify")
	assert_gte(float(change.get("press_delta", 0.0)), 0.06, "press lever did not push")
	assert_gte(float(change.get("line_delta", 0.0)), 0.08, "line lever did not push")
	assert_true(change.has("formation"), "formation lever did not gamble a shape")


func test_reason_survives_a_snapshot() -> void:
	var sheet := MatchDugoutSheet.new(9905, 60.0, [0, 0])
	MatchManagerTactics.apply(sheet.manager, 0, {"press_delta": 0.05}, "chasing")
	var before: Dictionary = sheet.manager.to_dict()
	var other := MatchDugoutSheet.new(9906, 60.0, [0, 0])
	other.manager.from_dict(before)
	assert_true(str(other.manager.decisions) == str(sheet.manager.decisions),
		"decisions did not round-trip")
	assert_eq(_last_reason(other.manager), "chasing", "reason was lost across the snapshot")
	DugoutConstraints.enabled = true
	DugoutConstraints.clear()
	assert_true(DugoutConstraints.audit("snapshot", {
		"before": before, "after": other.manager.to_dict()})["ok"],
		"a clean snapshot still breached")


func test_momentum_alone_does_not_change_decisions() -> void:
	var a := MatchDugoutSheet.new(9910, 75.0, [0, 1])
	var b := MatchDugoutSheet.new(9910, 75.0, [0, 1])
	a.momentum = [0.95, -0.95]
	b.momentum = [0.0, 0.0]
	for sheet in [a, b]:
		for p in sheet.players:
			if not p.is_gk:
				p.stamina = 0.50
		sheet.manager.eval_timer = 0.0
		sheet.manager.tick(0.0)
	assert_true(str(a.manager.decisions) == str(b.manager.decisions),
		"momentum alone changed dugout decisions")
	assert_true(str(a.manager.tactics_for(0).to_dict()) == str(b.manager.tactics_for(0).to_dict()),
		"momentum alone changed the tactics board")
	DugoutConstraints.enabled = true
	DugoutConstraints.clear()
	assert_true(DugoutConstraints.audit("momentum", {
		"momentum_only": true, "decision_changed": false})["ok"],
		"a clean momentum isolation still breached")


func test_the_toast_card_names_the_reason_cue() -> void:
	var hud := HudManagers.new(Color.BLACK, Color.WHITE, Color.WHITE, Color.GRAY)
	assert_eq(HudManagersCopy.tactics_reason_cue("goal_against"), "CONCEDED",
		"conceded cue drifted")
	assert_eq(HudManagersCopy.tactics_reason_cue("red_against"), "DOWN TO TEN",
		"down-to-ten cue drifted")
	assert_eq(HudManagersCopy.tactics_reason_cue("et_break"), "EXTRA TIME",
		"extra-time cue drifted")
	hud.card = {"type": "tactics", "reason": "chasing", "changes": ["more pressing"],
		"formation": "4-3-3", "mentality": "attacking", "manager": "Pep", "team": 0, "minute": 78}
	assert_eq(HudManagersCopy.heading(hud.card), "CHASING", "the toast heading lost its reason cue")
