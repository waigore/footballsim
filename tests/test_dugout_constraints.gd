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
	var eng := TestEngineBoot.match(9901)
	eng.phase = "play"
	eng.clock = 3600.0
	eng.score[0] = 0
	eng.score[1] = 2
	eng.manager.profiles[0]["levers"] = []
	var change: Dictionary = MatchManagerTactics.choose(eng.manager, 0, "goal_for")
	assert_true(change.is_empty(), "goal_for still proposed a trailing drop: %s" % str(change))
	DugoutConstraints.enabled = true
	DugoutConstraints.clear()
	assert_true(DugoutConstraints.audit("poll", {
		"trigger": "goal_for", "margin": -2, "dropped_while_trailing": false})["ok"],
		"a sane goal_for poll still breached")


func test_yellow_cards_do_not_move_the_board() -> void:
	var eng := TestEngineBoot.match(9902)
	eng.phase = "play"
	eng.clock = 2400.0
	var before: int = int(eng.manager.changes[0])
	eng.manager.on_event("card", {"team": 0, "red": false})
	assert_eq(int(eng.manager.changes[0]), before, "a yellow still spent a tactics change")


func test_an_early_red_bypasses_the_lockout() -> void:
	var reacted := 0
	for i in range(40):
		var eng := TestEngineBoot.match(5000 + i)
		eng.phase = "play"
		eng.clock = 480.0
		eng.manager.on_event("card", {"team": 0, "red": true})
		if int(eng.manager.changes[0]) > 0:
			reacted += 1
			var last: Dictionary = eng.manager.decisions[eng.manager.decisions.size() - 1]
			assert_eq(str(last.get("reason", "")), "red_against",
				"an early red did not record its reason")
	assert_gte(reacted, 2, "no manager reshaped after an early red")


func test_the_poll_never_fires_phase() -> void:
	var eng := TestEngineBoot.match(9903)
	eng.phase = "play"
	eng.clock = 3600.0
	eng.score[0] = 0
	eng.score[1] = 1
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			p.stamina = 0.90
	for i in range(5):
		eng.manager.tick(120.0)
	for row in eng.manager.decisions:
		assert_ne(str(row.get("reason", "")), "phase", "the poll still emitted phase")


func test_preferred_levers_amplify_chasing() -> void:
	var eng := TestEngineBoot.match(9904)
	eng.phase = "play"
	eng.clock = 4500.0
	eng.score[0] = 0
	eng.score[1] = 1
	eng.manager.profiles[0]["levers"] = ["mentality", "press", "line", "formation"]
	eng.manager.profiles[0]["risk"] = 0.70
	var change: Dictionary = MatchManagerTactics.choose(eng.manager, 0, "chasing")
	assert_eq(int(change.get("mentality_shift", 0)), 2, "mentality lever did not amplify")
	assert_gte(float(change.get("press_delta", 0.0)), 0.06, "press lever did not push")
	assert_gte(float(change.get("line_delta", 0.0)), 0.08, "line lever did not push")
	assert_true(change.has("formation"), "formation lever did not gamble a shape")


func test_reason_survives_a_snapshot() -> void:
	var eng := TestEngineBoot.match(9905)
	eng.phase = "play"
	eng.clock = 3600.0
	MatchManagerTactics.apply(eng.manager, 0, {"press_delta": 0.05}, "chasing")
	var snap: Dictionary = eng.manager.to_dict()
	var other := TestEngineBoot.match(9906)
	other.from_dict(eng.to_dict())
	assert_eq(str(other.manager.decisions), str(eng.manager.decisions),
		"decisions did not round-trip")
	assert_eq(str(other.manager.decisions[0].get("reason", "")), "chasing",
		"reason was lost across the snapshot")
	DugoutConstraints.enabled = true
	DugoutConstraints.clear()
	assert_true(DugoutConstraints.audit("snapshot", {
		"before": snap, "after": other.manager.to_dict()})["ok"],
		"a clean snapshot still breached")


func test_momentum_alone_does_not_change_decisions() -> void:
	var a := TestEngineBoot.match(9910)
	var b := TestEngineBoot.match(9910)
	a.phase = "play"
	b.phase = "play"
	a.clock = 4500.0
	b.clock = 4500.0
	a.score[0] = 0
	a.score[1] = 1
	b.score[0] = 0
	b.score[1] = 1
	a.momentum = [0.95, -0.95]
	b.momentum = [0.0, 0.0]
	for eng in [a, b]:
		for p in eng.players:
			if not p.is_gk:
				p.stamina = 0.50
		eng.manager.eval_timer = 0.0
		eng.manager.tick(0.0)
	assert_eq(str(a.manager.decisions), str(b.manager.decisions),
		"momentum alone changed dugout decisions")
	assert_eq(str(a.manager.tactics_for(0).to_dict()), str(b.manager.tactics_for(0).to_dict()),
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
